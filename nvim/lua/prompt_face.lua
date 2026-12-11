local M = {}

local function state_file()
    local root = vim.env.XDG_STATE_HOME
    if not root or root == "" then
        root = vim.fn.expand("~/.local/state")
    end
    return root .. "/prompt-face/state"
end

local function read_state()
    local ok, lines = pcall(vim.fn.readfile, state_file(), "", 1)
    return ok and lines[1] == "off" and "off" or "on"
end

local function save_state(value)
    local path = state_file()
    local directory = vim.fn.fnamemodify(path, ":h")
    if vim.fn.mkdir(directory, "p", 448) == 0 and vim.fn.isdirectory(directory) ~= 1 then
        return false
    end
    local temp = path .. ".tmp." .. vim.fn.getpid() .. "." .. vim.uv.hrtime()
    local ok, result = pcall(vim.fn.writefile, { value }, temp)
    if not ok or result ~= 0 then
        vim.fn.delete(temp)
        return false
    end
    local renamed = vim.uv.fs_rename(temp, path)
    if not renamed then
        vim.fn.delete(temp)
        return false
    end
    return true
end

function M.setup()
    vim.api.nvim_create_user_command("PromptFace", function(opts)
        local action = opts.args ~= "" and opts.args or "status"
        local state = read_state()
        if action == "toggle" then
            action = state == "on" and "off" or "on"
        end
        if action == "status" then
            vim.notify("Prompt face: " .. state)
        elseif action == "on" or action == "off" then
            if save_state(action) then
                vim.notify("Prompt face: " .. action)
            else
                vim.notify("Could not save prompt face preference", vim.log.levels.ERROR)
            end
        else
            vim.notify("Usage: :PromptFace on|off|toggle|status", vim.log.levels.ERROR)
        end
    end, {
        nargs = "?",
        complete = function() return { "on", "off", "toggle", "status" } end,
        desc = "Set the shell prompt face",
    })

    if vim.fn.maparg("<leader>3", "n") == "" then
        vim.keymap.set("n", "<leader>3", "<Cmd>PromptFace toggle<CR>", { desc = "Toggle :3 prompt" })
    end
end

return M
