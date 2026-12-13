# dmgbuild settings for Windowsill's install window.
# https://dmgbuild.readthedocs.io — layout must match make-background.swift and make-dmg-backdrop.py.
import os.path

application = defines.get("app", "Windowsill.app")  # noqa: F821 (dmgbuild provides `defines`)
appname = os.path.basename(application)

format = "UDZO"
filesystem = "HFS+"
files = [application]
symlinks = {"Applications": "/Applications"}

background = defines.get("background")  # noqa: F821
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
sidebar_width = 0

# Window position and size (points), top-left origin.
window_rect = ((240, 160), (640, 400))
default_view = "icon-view"
show_icon_preview = False
arrange_by = None
grid_spacing = 100
label_pos = "bottom"
text_size = 13
icon_size = 112
icon_locations = {appname: (190, 200), "Applications": (450, 200)}

# The mounted disk shows Windowsill's icon on the desktop and in Finder's sidebar, not a generic drive.
_volume_icon = defines.get("volume_icon")  # noqa: F821
if _volume_icon and os.path.exists(_volume_icon):
    icon = _volume_icon
