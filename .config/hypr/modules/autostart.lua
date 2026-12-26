hl.on("hyprland.start", function()
    hl.exec_cmd("setsid qs -n >/dev/null 2>&1 &")
end)
