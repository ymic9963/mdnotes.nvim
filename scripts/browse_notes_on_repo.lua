--[[
--
--Lua script that utilised the mdnotes API to convert WikiLinks to inline links
--
--This is useful for browsing your notes on a git repository host like GitHub where
--WikiLinks are not supported in their Markdown parser.
--
--See :h mdnotes-ci for a CI workflow example using this script
--
--]]

local path, new_path

local arg_str = arg[1]
if type(arg_str) == "string" then
    local paths = vim.split(arg_str, ",", {trimempty = true})
    if #paths ~= 2 then
        vim.print("ERROR: Must input args as 'script.lua <files dir>,<export dir>'")
        return
    end
    path = paths[1]
    new_path = paths[2]
else
    vim.print("ERROR: Must input args as 'script.lua <files dir>,<export dir>'")
    return
end

if not path or not new_path then
    vim.print("ERROR: Paths arg not parsed")
    return
end

local mdn_path = "mdnotes.nvim"
vim.cmd('set rtp+=' .. mdn_path)

local mdn = require('mdnotes')
mdn.setup()

if vim.fn.isdirectory(new_path) == 0 then
    vim.uv.fs_mkdir(new_path, tonumber('777', 8))
end

if path ~= new_path then
    local files = mdn.get_files_in_dir(path, {extension = ".md", hidden = false, fs_type = "file"})
    for _, file in ipairs(files) do
        local file_path = vim.fs.joinpath(path, file)
        local new_file_path = vim.fs.joinpath(new_path, file)
        local success, err = vim.uv.fs_copyfile(file_path, new_file_path)
        if not success then
            vim.print(err)
        else
            vim.print("Copied '" .. file .. "' to '" .. new_path .. "'")
        end
    end
end

local wl = require('mdnotes.wikilink')
local new_files = mdn.get_files_in_dir(new_path, {extension = ".md", hidden = false, fs_type = "file"})
for _, file in ipairs(new_files) do
    local new_file_path = vim.fs.joinpath(new_path, file)
    local buf = vim.fn.bufadd(new_file_path)
    if buf == 0 then
        vim.print("Could not add buffer for '" .. new_file_path .. "'")
    end
    vim.fn.bufload(buf)

    local parsed_tbl = vim.api.nvim_buf_call(buf, function()
        return wl.parse_lines({ location = {startl = 1, endl = vim.fn.line("$"), buf = buf }, silent = true})
    end)

    if not vim.tbl_isempty(parsed_tbl) then
        -- Converting changes the original position so convert
        -- from the end of the line backwards by sorting
        table.sort(parsed_tbl, function (a, b)
            return a.col_start > b.col_start
        end)
        for _, v in ipairs(parsed_tbl) do
            local il = wl.convert_to_inline({
                move_cursor = false,
                location = {
                    buf = v.buf,
                    lnum = v.lnum,
                    col_start = v.col_start + 2, -- +1 because WikiLinks get recognised as shortcut links
                    col_end = v.col_end
                }
            })
            if il ~= nil then
                vim.print(file .. ":" .. v.raw .. ":" .. v.lnum .. ":" .. v.col_start .. " => " .. il.raw)
            else
                vim.print("ERROR: " .. file .. ":" .. v.raw .. ":" .. v.lnum .. ":" .. v.col_start)
            end
        end

        vim.api.nvim_buf_call(buf, function()
            vim.cmd.update({mods = {silent = true }})
        end)
    end
end
