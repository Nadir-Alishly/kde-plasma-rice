// kde-plasma-rice :: panels (Plasma 6 scripting)
//
// Run via:
//   qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "<this file>"
//
// Wallpaper lifecycle is handled separately by setup-wallpaper.sh.
//
// WARNING: this rebuilds the panel layout from scratch. Any existing panels
// (and their pinned apps) are removed and replaced by the two rice panels.

// ---- remove any existing panels -----------------------------------------
panels().forEach(function (p) { p.remove(); });

// ---- top bar ------------------------------------------------------------
// launcher | global menu | spacer | clock | spacer | pager | system tray
var top = new Panel();
top.location = "top";
top.height = 30;
top.floating = true;
top.hiding = "none";
["org.kde.plasma.kickoff",
 "org.kde.plasma.appmenu",
 "org.kde.plasma.panelspacer",
 "org.kde.plasma.digitalclock",
 "org.kde.plasma.panelspacer",
 "org.kde.plasma.pager",
 "org.kde.plasma.systemtray"].forEach(function (w) { top.addWidget(w); });

// ---- bottom dock --------------------------------------------------------
// icons-only task manager, floating, centered, auto-hide
var dock = new Panel();
dock.location = "bottom";
dock.height = 60;
dock.floating = true;
dock.alignment = "center";
dock.hiding = "autohide";
dock.addWidget("org.kde.plasma.icontasks");
