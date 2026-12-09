-- macOS-style desktop theme with the macOS-White cursor.
hl.env("XCURSOR_THEME", "macOS-White")
hl.env("XCURSOR_SIZE", "24")

hl.on("hyprland.start", function()
    hl.exec_cmd("gsettings set org.gnome.desktop.interface gtk-theme MacTahoe-Dark-alt")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme prefer-dark")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface icon-theme breeze-dark")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme macOS-White")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size 24")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface accent-color slate")
    hl.exec_cmd("gsettings set org.gnome.desktop.wm.preferences button-layout ':maximize,close'")
    hl.exec_cmd("hyprctl setcursor macOS-White 24")
end)
