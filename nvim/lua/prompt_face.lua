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
    local value = ok and lines[1] or nil
    return (value == "off" or value == "cat") and value or "on"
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

function M.choices()
    local state = read_state()
    local choices = { { ":3", "on", "3" }, { "Cat face", "cat", "c" }, { "Original prompt", "off", "o" } }
    return vim.tbl_map(function(item)
        local choice = item[2]
        return {
            label = item[1] .. (state == choice and " (active)" or ""),
            shortcut = item[3],
            action = function() vim.cmd("PromptFace " .. choice) end,
        }
    end, choices)
end

function M.setup()
    vim.api.nvim_create_user_command("PromptFace", function(opts)
        local action = opts.args ~= "" and opts.args or "status"
        local state = read_state()
        if action == "toggle" then
            action = state ~= "off" and "off" or "on"
        elseif action == "cycle" then
            action = state == "on" and "cat" or "on"
        elseif action == ":3" then
            action = "on"
        end
        if action == "status" then
            vim.notify("Prompt face: " .. state)
        elseif action == "on" or action == "cat" or action == "off" then
            if save_state(action) then
                vim.notify("Prompt face: " .. action)
            else
                vim.notify("Could not save prompt face preference", vim.log.levels.ERROR)
            end
        else
            vim.notify("Usage: :PromptFace on|:3|cat|off|toggle|cycle|status", vim.log.levels.ERROR)
        end
    end, {
        nargs = "?",
        complete = function() return { "on", ":3", "cat", "off", "toggle", "cycle", "status" } end,
        desc = "Set the shell prompt face",
    })

    if vim.fn.maparg("<leader>cP", "n") == "" then
        vim.keymap.set("n", "<leader>cP", "<Cmd>PromptFace cycle<CR>", { desc = "Cycle :3 / cat prompt" })
    end
    if vim.fn.maparg("<leader>3", "n") == "" then
        vim.keymap.set("n", "<leader>3", "<Cmd>PromptFace toggle<CR>", { desc = "Toggle prompt style" })
    end
end

return M
