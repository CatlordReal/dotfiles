-- Keep native compilation databases authoritative. For cpp_runner's direct-g++
-- projects only, supply clangd with a private, cached approximation of its flags.
local M = {}
local uv = vim.uv or vim.loop

M.cmd = { "clangd", "--background-index", "--background-index-priority=low", "--header-insertion=iwyu" }

local function realpath(path)
  return type(path) == "string" and uv.fs_realpath(path) or nil
end

local function exists(path)
  return uv.fs_stat(path) ~= nil
end

local function read_json(path)
  local file = io.open(path, "r")
  if not file then return end
  local data = file:read(131073)
  file:close()
  if not data or #data > 131072 then return end
  local ok, result = pcall(vim.json.decode, data)
  return ok and result or nil
end

local build_markers = {
  "compile_commands.json", "compile_flags.txt", ".clangd", "CMakeLists.txt",
  "Makefile", "makefile", "GNUmakefile", "meson.build", "build.ninja",
  "CMakePresets.json", "CMakeUserPresets.json", "configure.ac",
  "BUILD", "BUILD.bazel", "WORKSPACE", "WORKSPACE.bazel",
}

local function has_metadata(dir)
  for _, name in ipairs(build_markers) do
    if exists(dir .. "/" .. name) then return true end
  end
  return exists(dir .. "/build/compile_commands.json")
end

local function is_cpp(path)
  local ext = path:match("%.([^./]+)$")
  if not ext then return false end
  return vim.tbl_contains({ "c", "C", "cc", "cpp", "cxx", "c++", "h", "H", "hh", "hpp", "hxx", "h++" }, ext)
end

local function is_header(path)
  return path:match("%.[hH][+hpx]*$") ~= nil
end

local function generate(root, state)
  root = realpath(root)
  local project = type(state) == "table" and state.project
  if not root or root == "/" or root == vim.env.HOME or type(project) ~= "table"
      or project.kind ~= "g++" or realpath(project.root) ~= root
      or type(state.compiler) ~= "string" or vim.fn.fnamemodify(state.compiler, ":t") ~= "g++"
      or type(state.standard) ~= "string" or not state.standard:match("^c%+%+%d+$")
      or type(state.flags) ~= "table" or not vim.islist(state.flags)
      or vim.fn.executable(state.compiler) ~= 1 then return end

  for _, flag in ipairs(state.flags) do
    -- Conservative: only ordinary options; response files and compile/output
    -- operations are not safe to reinterpret as a compilation database.
    if type(flag) ~= "string" or flag:match("^@") or flag == "-o" or flag:match("^%-o.+")
        or flag == "-c" or flag == "-S" or flag == "-E" then return end
  end
  local current = root
  while current do
    if has_metadata(current) then return end
    local parent = vim.fs.dirname(current)
    if parent == current then break end
    current = parent
  end
  local build = type(project.build_dir) == "string" and project.build_dir or "build"
  local build_path = build:sub(1, 1) == "/" and build or root .. "/" .. build
  if exists(build_path .. "/compile_commands.json") then return end

  local result = vim.system({ "git", "-C", root, "ls-files", "--cached", "--others", "--exclude-standard", "-z" },
    { text = false }):wait(1500)
  if result.code ~= 0 or not result.stdout or #result.stdout > 262144 then return end
  local files, seen, dirs = {}, {}, {}
  for rel in result.stdout:gmatch("([^%z]+)%z") do
    if is_cpp(rel) then
      local absolute = root .. "/" .. rel
      local resolved = realpath(absolute)
      if resolved and resolved == absolute and not seen[absolute] and uv.fs_stat(absolute).type == "file" then
        -- Do not override nested build-managed projects.
        local dir = vim.fs.dirname(absolute)
        while dir ~= root and not dirs[dir] do
          if has_metadata(dir) then return end
          dirs[dir] = true
          dir = vim.fs.dirname(dir)
        end
        seen[absolute] = true
        files[#files + 1] = absolute
        if #files > 500 then return end
      end
    end
  end
  if #files == 0 then return end
  table.sort(files)

  local commands = {}
  for _, file in ipairs(files) do
    local argv = { state.compiler, "-std=" .. state.standard }
    vim.list_extend(argv, state.flags)
    if is_header(file) then vim.list_extend(argv, { "-x", "c++-header" }) end
    vim.list_extend(argv, { "-c", file })
    commands[#commands + 1] = { directory = root, file = file, arguments = argv }
  end
  local dir = vim.fn.stdpath("cache") .. "/dotfiles-clangd/" .. vim.fn.sha256(root)
  vim.fn.mkdir(dir, "p", 448)
  local target = dir .. "/compile_commands.json"
  local temp = target .. "." .. vim.fn.getpid() .. ".tmp"
  local fd = uv.fs_open(temp, "w", 384)
  if not fd then return end
  local payload = vim.json.encode(commands)
  local ok = uv.fs_write(fd, payload, 0)
  uv.fs_close(fd)
  if ok and ok == #payload and uv.fs_rename(temp, target) then return dir end
  uv.fs_unlink(temp)
end

function M.before_init(params, config)
  if not config.root_dir or type(config.root_dir) ~= "string" then return end
  -- Explicit paths/settings supplied by another configuration win.
  if type(params.initializationOptions) == "table" and params.initializationOptions.compilationDatabasePath then return end
  if type(config.init_options) == "table" and config.init_options.compilationDatabasePath then return end
  for _, arg in ipairs(config.cmd or {}) do
    if type(arg) == "string" and arg:match("^%-%-compile%-commands%-dir") then return end
  end
  local ok, dir = pcall(generate, config.root_dir, read_json(vim.fn.stdpath("state") .. "/cpp_runner.json"))
  if ok and dir then
    params.initializationOptions = vim.tbl_extend("force", params.initializationOptions or {}, { compilationDatabasePath = dir })
  end
end

return M
