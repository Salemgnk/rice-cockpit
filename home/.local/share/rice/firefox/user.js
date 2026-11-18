// Réglages posés par le rice « cockpit ».
// Autorise les fichiers chrome/userChrome.css et chrome/userContent.css.
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
// Interface et pages en mode sombre.
user_pref("ui.systemUsesDarkTheme", 1);
user_pref("layout.css.prefers-color-scheme.content-override", 0);
user_pref("browser.theme.toolbar-theme", 0);
user_pref("browser.theme.content-theme", 0);
// Nécessaire pour le dessin des équerres et des fonds personnalisés.
user_pref("svg.context-properties.content.enabled", true);
