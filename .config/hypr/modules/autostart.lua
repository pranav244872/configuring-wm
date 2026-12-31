hl.on("hyprland.start", function()
    hl.exec_cmd("setsid qs -n >/dev/null 2>&1 &")
    hl.exec_cmd("setsid qbittorrent >/dev/null 2>&1 &")
end)
