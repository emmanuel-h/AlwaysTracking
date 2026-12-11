-- Translations. The English text is the key: a line missing from a language shows in English.
-- To add a language, copy one block, change the locale code (see GetLocale()) and translate the
-- right-hand side, then add the language to LANGUAGES. Keep %s and %d in the same order: they are
-- filled in by the addon.
local _, ns = ...

local LOCALES, ALIASES = {}, {}

-- The languages offered in the options, each named in its own language.
ns.LANGUAGES = {
  { code = "enUS", name = "English" },
  { code = "frFR", name = "Français" },
  { code = "deDE", name = "Deutsch" },
}
do
  local L = {}
  LOCALES.frFR = L
  -- Words /at track and /at alternate understand, besides the game's own tracking names.
  ALIASES.frFR = {
    herbe = "herbs", herbes = "herbs", herboristerie = "herbs",
    minerai = "minerals", minerais = "minerals", gisement = "minerals", minage = "minerals",
    ["trésor"] = "treasure", tresor = "treasure",
    poisson = "fish", ["pêche"] = "fish", peche = "fish",
  }

  L["Find Herbs"] = "Découverte d'herbes"
  L["Find Minerals"] = "Découverte de gisements"
  L["Find Treasure"] = "Découverte de trésors"
  L["Find Fish"] = "Découverte de poissons"

  L["starting"] = "démarrage"
  L["spell %s"] = "sort %s"
  L["%s (not known)"] = "%s (non appris)"
  L["Blizzard blocks it until you /reload"] = "Blizzard le bloque jusqu'au prochain /reload"
  L["in a battleground or arena"] = "en champ de bataille ou en arène"
  L["dead"] = "mort"
  L["%s can't be cast right now"] = "%s ne peut pas être lancé pour l'instant"
  L["it"] = "le suivi"
  L["just resurrected"] = "tout juste ressuscité"
  L["in combat"] = "en combat"
  L["on a flight"] = "en vol"
  L["casting"] = "incantation en cours"
  L["on cooldown"] = "en recharge"
  L["this character doesn't know %s yet"] = "ce personnage ne connaît pas encore %s"
  L["%s is on"] = "%s est actif"
  L["another tracking"] = "un autre suivi"
  L["%s turned on."] = "%s activé."
  L["%s back on (first time)."] = "%s réactivé (première fois)."
  L["%s back on (%d times)."] = "%s réactivé (%d fois)."
  L["Back on once."] = "Réactivé une fois."
  L["Back on %d times."] = "Réactivé %d fois."
  L["Timed attempts don't take, so tracking now turns on with your next movement key or click."] = "Les tentatives automatiques ne fonctionnent pas : le suivi s'active désormais à votre prochaine touche de déplacement ou à votre prochain clic."
  L["error: %s"] = "erreur : %s"
  L["disabled"] = "désactivé"
  L["alternating with %s"] = "alterne avec %s"
  L["waiting: %s"] = "en attente : %s"
  L["waiting for your next key press"] = "en attente de votre prochaine touche"
  L["turning on %s"] = "activation de %s"
  L["%s is on, alternating once mounted"] = "%s est actif, alternance une fois en monture"
  L["alternating paused: %s"] = "alternance en pause : %s"
  L["alternating %s and %s"] = "alterne %s et %s"
  L["Choose Ignore in Blizzard's warning."] = "Choisissez Ignorer dans l'avertissement de Blizzard."
  L["Blizzard blocked the timed check, so tracking now turns on with your next movement key or click."] = "Blizzard a bloqué la vérification automatique : le suivi s'active désormais à votre prochaine touche de déplacement ou à votre prochain clic."
  L["Blizzard blocks it on key presses too, so it stays off until you /reload."] = "Blizzard le bloque aussi sur les touches : le suivi reste inactif jusqu'au prochain /reload."

  L["Enabled"] = "Activé"
  L["Keep the chosen tracking on."] = "Garde le suivi choisi actif."
  L["Tracking (This Character)"] = "Suivi (ce personnage)"
  L["Which tracking to keep on. Each character keeps its own choice; until you pick one, it keeps the first gathering tracking it knows."] = "Le suivi à garder actif. Chaque personnage a son propre choix ; tant que vous n'en choisissez pas, il garde le premier suivi de récolte qu'il connaît."
  L["Unlearned"] = "Non appris"
  L["Also list the gathering tracking (herbs, minerals, treasure, fish) this character hasn't learned yet. A choice it hasn't learned turns on as soon as it learns it."] = "Liste aussi les suivis de récolte (herbes, gisements, trésors, poissons) que ce personnage n'a pas encore appris. Un suivi choisi avant d'être appris s'active dès qu'il l'apprend."
  L["Alternate (This Character)"] = "Alterner (ce personnage)"
  L["Switch between this tracking and a second one every few seconds, so both show on the minimap, such as herbs and ore. Each switch is a spell cast and takes the global cooldown."] = "Passe de ce suivi à un second toutes les quelques secondes, pour voir les deux sur la minicarte, par exemple les herbes et les gisements. Chaque changement est un sort et déclenche le temps de recharge global."
  L["Alternate With"] = "Alterner avec"
  L["The second tracking. Until you pick one, it is the next gathering tracking this character knows."] = "Le second suivi. Tant que vous n'en choisissez pas, c'est le suivi de récolte suivant que ce personnage connaît."
  L["Switch Every"] = "Changer toutes les"
  L["%d sec"] = "%d s"
  L["Seconds between switches when alternating."] = "Secondes entre deux changements pendant l'alternance."
  L["Only While Mounted"] = "Seulement en monture"
  L["Alternate only while mounted or in a druid travel form. Otherwise the main tracking stays on."] = "N'alterne qu'en monture ou en forme de voyage de druide. Sinon, le suivi principal reste actif."
  L["Check Every"] = "Vérifier toutes les"
  L["%d min"] = "%d min"
  L["How often to check that the tracking is still on."] = "À quelle fréquence vérifier que le suivi est toujours actif."
  L["Wait After Resurrection"] = "Attente après résurrection"
  L["Time to buff up after a resurrection before the tracking cast takes the global cooldown."] = "Le temps de vous rebuffer après une résurrection, avant que le sort de suivi ne déclenche le temps de recharge global."
  L["Replace Other Tracking"] = "Remplacer un autre suivi"
  L["Also turn the chosen tracking on when you picked another one yourself."] = "Active aussi le suivi choisi quand vous en avez activé un autre vous-même."
  L["Chat Message"] = "Message dans la discussion"
  L["Say so in chat when the tracking is turned back on."] = "Le signale dans la fenêtre de discussion quand le suivi est réactivé."

  L["the options open after combat."] = "les options s'ouvriront après le combat."
  L["Disabled"] = "Désactivé"
  L["Click to open the options."] = "Cliquez pour ouvrir les options."
  L["no tracking matches '%s'."] = "aucun suivi ne correspond à « %s »."
  L["choose from: %s."] = "choix possibles : %s."
  L["%s, tracking %s, check every %d min, %s."] = "%s, suivi %s, vérification toutes les %d min, %s."
  L["on"] = "actif"
  L["off"] = "inactif"
  L["Timed checks are refused, so it acts on your next movement key or click."] = "Les vérifications automatiques sont refusées : il agit à votre prochaine touche de déplacement ou à votre prochain clic."
  L["Override is on: it replaces another tracking that is on."] = "Le remplacement est actif : il remplace un autre suivi actif."
  L["Alternates with %s every %d sec, while mounted."] = "Alterne avec %s toutes les %d s, en monture."
  L["Alternates with %s every %d sec."] = "Alterne avec %s toutes les %d s."
  L["Alternating is on, but there is no second tracking: /at alternate <name> picks one."] = "L'alternance est active, mais il n'y a pas de second suivi : /at alternate <nom> en choisit un."
  L["commands:"] = "commandes :"
  L["status"] = "état"
  L["open the options panel"] = "ouvrir les options"
  L["turn the addon on or off"] = "activer ou désactiver l'addon"
  L["this character's tracking, such as herbs, ore or beasts"] = "le suivi de ce personnage, par exemple herbes, minerai ou bêtes"
  L["go back to the first gathering tracking this character knows"] = "revenir au premier suivi de récolte que ce personnage connaît"
  L["toggle alternating with a second tracking, such as herbs and ore"] = "activer ou désactiver l'alternance avec un second suivi, par exemple herbes et minerai"
  L["alternate with this tracking"] = "alterner avec ce suivi"
  L["how often to check (1-60)"] = "fréquence de vérification (1-60)"
  L["wait after resurrection before tracking (0-120)"] = "attente après résurrection avant le suivi (0-120)"
  L["check right away"] = "vérifier tout de suite"
  L["also replace another tracking that is on"] = "remplacer aussi un autre suivi actif"
  L["toggle choosing gathering tracking this character hasn't learned yet"] = "proposer ou non les suivis de récolte que ce personnage n'a pas encore appris"
  L["toggle the chat message when tracking is turned back on"] = "activer ou désactiver le message quand le suivi est réactivé"
  L["this character hasn't learned it; %s lets you choose it anyway."] = "ce personnage ne l'a pas appris ; %s permet de le choisir quand même."
  L["the same, for the second tracking"] = "la même chose, pour le second suivi"
  L["alternating off."] = "alternance désactivée."
  L["the interval is a number of minutes from 1 to 60."] = "l'intervalle est un nombre de minutes de 1 à 60."
  L["after resurrection, tracking waits %d seconds."] = "après une résurrection, le suivi attend %d secondes."
  L["the resurrection delay is a number of seconds from 0 to 120."] = "l'attente après résurrection est un nombre de secondes de 0 à 120."
  L["unlearned gathering tracking can be chosen."] = "les suivis de récolte non appris peuvent être choisis."
  L["only learned tracking can be chosen."] = "seuls les suivis appris peuvent être choisis."
  L["chat message on."] = "message activé."
  L["chat message off."] = "message désactivé."

  L["Tracking"] = "Suivi"
  L["Alternating"] = "Alternance"
  L["Checks"] = "Vérifications"
  L["Display"] = "Affichage"
  L["Language"] = "Langue"
  L["Game Language"] = "Langue du jeu"
  L["language: %s."] = "langue : %s."
  L["the addon's language"] = "la langue de l'addon"
  L["The language of the options, messages and help. Names of other tracking spells, such as hunter tracks, always come from the game."] = "La langue des options, des messages et de l'aide. Les noms des autres sorts de suivi, comme le pistage des chasseurs, viennent toujours du jeu."

  L["Hasn't needed to turn your tracking back on yet."] = "N'a encore jamais eu besoin de réactiver votre suivi."
  L["Turned your tracking back on once"] = "A réactivé votre suivi une fois"
  L["Turned your tracking back on %d times"] = "A réactivé votre suivi %d fois"
  L["(%d this session)"] = "(%d pendant cette session)"

  L["Druid Forms"] = "Formes de druide"
  L["Form"] = "Forme"
  L["The form to choose a tracking for. It starts on the form you are in."] = "La forme pour laquelle choisir un suivi. Elle commence sur la forme dans laquelle vous êtes."
  L["Tracking in This Form"] = "Suivi dans cette forme"
  L["The tracking to keep on in this form, such as Track Humanoids in Cat Form. Main Tracking keeps this character's tracking from the Tracking section."] = "Le suivi à garder actif dans cette forme, par exemple le pistage des humanoïdes en forme de félin. Suivi principal garde le suivi de ce personnage choisi dans la section Suivi."
  L["Main Tracking"] = "Suivi principal"
  L["No forms yet"] = "Aucune forme pour l'instant"
  L["%s: %s"] = "%s : %s"
  L["form tracking: %s."] = "suivi par forme : %s."
  L["no form has its own tracking."] = "aucune forme n'a son propre suivi."
  L["no form matches '%s'."] = "aucune forme ne correspond à « %s »."
  L["the tracking to keep on in a form, such as /at form cat humanoids"] = "le suivi à garder dans une forme, par exemple /at form félin humanoïdes"

end

do
  local L = {}
  LOCALES.deDE = L
  -- Words /at track and /at alternate understand, besides the game's own tracking names.
  ALIASES.deDE = {
    ["kräuter"] = "herbs", ["kräuterkunde"] = "herbs",
    erz = "minerals", bergbau = "minerals", mineralien = "minerals",
    schatz = "treasure", ["schätze"] = "treasure",
    fisch = "fish", fische = "fish", angeln = "fish",
  }

  L["Find Herbs"] = "Kräutersuche"
  L["Find Minerals"] = "Mineraliensuche"
  L["Find Treasure"] = "Schatzsuche"
  L["Find Fish"] = "Fischsuche"

  L["starting"] = "startet"
  L["spell %s"] = "Zauber %s"
  L["%s (not known)"] = "%s (nicht erlernt)"
  L["Blizzard blocks it until you /reload"] = "Blizzard blockiert es bis zum nächsten /reload"
  L["in a battleground or arena"] = "auf einem Schlachtfeld oder in einer Arena"
  L["dead"] = "tot"
  L["%s can't be cast right now"] = "%s kann gerade nicht gewirkt werden"
  L["it"] = "das Aufspüren"
  L["just resurrected"] = "gerade wiederbelebt"
  L["in combat"] = "im Kampf"
  L["on a flight"] = "auf einem Flug"
  L["casting"] = "wirkt gerade"
  L["on cooldown"] = "Abklingzeit läuft"
  L["this character doesn't know %s yet"] = "dieser Charakter kennt %s noch nicht"
  L["%s is on"] = "%s ist aktiv"
  L["another tracking"] = "ein anderes Aufspüren"
  L["%s turned on."] = "%s aktiviert."
  L["%s back on (first time)."] = "%s wieder aktiviert (zum ersten Mal)."
  L["%s back on (%d times)."] = "%s wieder aktiviert (%d-mal)."
  L["Back on once."] = "Einmal wieder aktiviert."
  L["Back on %d times."] = "%d-mal wieder aktiviert."
  L["Timed attempts don't take, so tracking now turns on with your next movement key or click."] = "Zeitgesteuerte Versuche greifen nicht, daher wird das Aufspüren ab jetzt mit deiner nächsten Bewegungstaste oder deinem nächsten Klick aktiviert."
  L["error: %s"] = "Fehler: %s"
  L["disabled"] = "deaktiviert"
  L["alternating with %s"] = "wechselt mit %s"
  L["waiting: %s"] = "wartet: %s"
  L["waiting for your next key press"] = "wartet auf deinen nächsten Tastendruck"
  L["turning on %s"] = "aktiviere %s"
  L["%s is on, alternating once mounted"] = "%s ist aktiv, Wechsel beginnt auf dem Reittier"
  L["alternating paused: %s"] = "Wechsel pausiert: %s"
  L["alternating %s and %s"] = "wechselt zwischen %s und %s"
  L["Choose Ignore in Blizzard's warning."] = "Wähle in Blizzards Warnung „Ignorieren“."
  L["Blizzard blocked the timed check, so tracking now turns on with your next movement key or click."] = "Blizzard hat die zeitgesteuerte Prüfung blockiert, daher wird das Aufspüren ab jetzt mit deiner nächsten Bewegungstaste oder deinem nächsten Klick aktiviert."
  L["Blizzard blocks it on key presses too, so it stays off until you /reload."] = "Blizzard blockiert es auch bei Tastendrücken, daher bleibt es bis zum nächsten /reload aus."

  L["Enabled"] = "Aktiviert"
  L["Keep the chosen tracking on."] = "Hält das gewählte Aufspüren aktiv."
  L["Tracking (This Character)"] = "Aufspüren (dieser Charakter)"
  L["Which tracking to keep on. Each character keeps its own choice; until you pick one, it keeps the first gathering tracking it knows."] = "Welches Aufspüren aktiv bleiben soll. Jeder Charakter hat seine eigene Wahl; solange du keine triffst, nutzt er das erste Sammel-Aufspüren, das er kennt."
  L["Unlearned"] = "Nicht erlernt"
  L["Also list the gathering tracking (herbs, minerals, treasure, fish) this character hasn't learned yet. A choice it hasn't learned turns on as soon as it learns it."] = "Listet auch das Sammel-Aufspüren (Kräuter, Mineralien, Schätze, Fische), das dieser Charakter noch nicht erlernt hat. Eine solche Wahl wird aktiviert, sobald er es erlernt."
  L["Alternate (This Character)"] = "Wechseln (dieser Charakter)"
  L["Switch between this tracking and a second one every few seconds, so both show on the minimap, such as herbs and ore. Each switch is a spell cast and takes the global cooldown."] = "Wechselt alle paar Sekunden zwischen diesem und einem zweiten Aufspüren, damit beide auf der Minikarte erscheinen, zum Beispiel Kräuter und Erz. Jeder Wechsel ist ein Zauber und löst die globale Abklingzeit aus."
  L["Alternate With"] = "Wechseln mit"
  L["The second tracking. Until you pick one, it is the next gathering tracking this character knows."] = "Das zweite Aufspüren. Solange du keins wählst, ist es das nächste Sammel-Aufspüren, das dieser Charakter kennt."
  L["Switch Every"] = "Wechseln alle"
  L["%d sec"] = "%d Sek."
  L["Seconds between switches when alternating."] = "Sekunden zwischen zwei Wechseln."
  L["Only While Mounted"] = "Nur auf dem Reittier"
  L["Alternate only while mounted or in a druid travel form. Otherwise the main tracking stays on."] = "Wechselt nur auf einem Reittier oder in Reisegestalt eines Druiden. Sonst bleibt das Haupt-Aufspüren aktiv."
  L["Check Every"] = "Prüfen alle"
  L["%d min"] = "%d Min."
  L["How often to check that the tracking is still on."] = "Wie oft geprüft wird, ob das Aufspüren noch aktiv ist."
  L["Wait After Resurrection"] = "Warten nach Wiederbelebung"
  L["Time to buff up after a resurrection before the tracking cast takes the global cooldown."] = "Zeit zum Buffen nach einer Wiederbelebung, bevor der Aufspür-Zauber die globale Abklingzeit auslöst."
  L["Replace Other Tracking"] = "Anderes Aufspüren ersetzen"
  L["Also turn the chosen tracking on when you picked another one yourself."] = "Aktiviert das gewählte Aufspüren auch dann, wenn du selbst ein anderes gewählt hast."
  L["Chat Message"] = "Chatnachricht"
  L["Say so in chat when the tracking is turned back on."] = "Meldet im Chat, wenn das Aufspüren wieder aktiviert wird."

  L["the options open after combat."] = "die Optionen öffnen sich nach dem Kampf."
  L["Disabled"] = "Deaktiviert"
  L["Click to open the options."] = "Klicken, um die Optionen zu öffnen."
  L["no tracking matches '%s'."] = "kein Aufspüren passt zu „%s“."
  L["choose from: %s."] = "zur Auswahl: %s."
  L["%s, tracking %s, check every %d min, %s."] = "%s, Aufspüren %s, Prüfung alle %d Min., %s."
  L["on"] = "an"
  L["off"] = "aus"
  L["Timed checks are refused, so it acts on your next movement key or click."] = "Zeitgesteuerte Prüfungen werden abgelehnt, daher reagiert es auf deine nächste Bewegungstaste oder deinen nächsten Klick."
  L["Override is on: it replaces another tracking that is on."] = "Ersetzen ist an: ein anderes aktives Aufspüren wird ersetzt."
  L["Alternates with %s every %d sec, while mounted."] = "Wechselt mit %s alle %d Sek., auf dem Reittier."
  L["Alternates with %s every %d sec."] = "Wechselt mit %s alle %d Sek."
  L["Alternating is on, but there is no second tracking: /at alternate <name> picks one."] = "Wechseln ist an, aber es gibt kein zweites Aufspüren: /at alternate <Name> wählt eins."
  L["commands:"] = "Befehle:"
  L["status"] = "Status"
  L["open the options panel"] = "Optionen öffnen"
  L["turn the addon on or off"] = "Addon ein- oder ausschalten"
  L["this character's tracking, such as herbs, ore or beasts"] = "das Aufspüren dieses Charakters, zum Beispiel Kräuter, Erz oder Wildtiere"
  L["go back to the first gathering tracking this character knows"] = "zurück zum ersten Sammel-Aufspüren, das dieser Charakter kennt"
  L["toggle alternating with a second tracking, such as herbs and ore"] = "Wechsel mit einem zweiten Aufspüren ein- oder ausschalten, zum Beispiel Kräuter und Erz"
  L["alternate with this tracking"] = "mit diesem Aufspüren wechseln"
  L["how often to check (1-60)"] = "wie oft geprüft wird (1-60)"
  L["wait after resurrection before tracking (0-120)"] = "Wartezeit nach Wiederbelebung (0-120)"
  L["check right away"] = "sofort prüfen"
  L["also replace another tracking that is on"] = "auch ein anderes aktives Aufspüren ersetzen"
  L["toggle choosing gathering tracking this character hasn't learned yet"] = "nicht erlerntes Sammel-Aufspüren anbieten oder nicht"
  L["toggle the chat message when tracking is turned back on"] = "Chatnachricht beim Wiederaktivieren ein- oder ausschalten"
  L["this character hasn't learned it; %s lets you choose it anyway."] = "dieser Charakter hat es nicht erlernt; mit %s kannst du es trotzdem wählen."
  L["the same, for the second tracking"] = "dasselbe für das zweite Aufspüren"
  L["alternating off."] = "Wechseln aus."
  L["the interval is a number of minutes from 1 to 60."] = "das Intervall ist eine Zahl von 1 bis 60 Minuten."
  L["after resurrection, tracking waits %d seconds."] = "nach einer Wiederbelebung wartet das Aufspüren %d Sekunden."
  L["the resurrection delay is a number of seconds from 0 to 120."] = "die Wartezeit nach Wiederbelebung ist eine Zahl von 0 bis 120 Sekunden."
  L["unlearned gathering tracking can be chosen."] = "nicht erlerntes Sammel-Aufspüren kann gewählt werden."
  L["only learned tracking can be chosen."] = "nur erlerntes Aufspüren kann gewählt werden."
  L["chat message on."] = "Chatnachricht an."
  L["chat message off."] = "Chatnachricht aus."

  L["Tracking"] = "Aufspüren"
  L["Alternating"] = "Wechseln"
  L["Checks"] = "Prüfungen"
  L["Display"] = "Anzeige"
  L["Language"] = "Sprache"
  L["Game Language"] = "Sprache des Spiels"
  L["language: %s."] = "Sprache: %s."
  L["the addon's language"] = "die Sprache des Addons"
  L["The language of the options, messages and help. Names of other tracking spells, such as hunter tracks, always come from the game."] = "Die Sprache der Optionen, Meldungen und Hilfe. Die Namen anderer Aufspür-Zauber, etwa für Jäger, kommen immer aus dem Spiel."

  L["Hasn't needed to turn your tracking back on yet."] = "Musste dein Aufspüren noch nie wieder aktivieren."
  L["Turned your tracking back on once"] = "Hat dein Aufspüren einmal wieder aktiviert"
  L["Turned your tracking back on %d times"] = "Hat dein Aufspüren %d-mal wieder aktiviert"
  L["(%d this session)"] = "(%d in dieser Sitzung)"

  L["Druid Forms"] = "Druidengestalten"
  L["Form"] = "Gestalt"
  L["The form to choose a tracking for. It starts on the form you are in."] = "Die Gestalt, für die du ein Aufspüren wählst. Sie beginnt mit der Gestalt, in der du bist."
  L["Tracking in This Form"] = "Aufspüren in dieser Gestalt"
  L["The tracking to keep on in this form, such as Track Humanoids in Cat Form. Main Tracking keeps this character's tracking from the Tracking section."] = "Das Aufspüren, das in dieser Gestalt aktiv bleibt, etwa Humanoide aufspüren in Katzengestalt. Haupt-Aufspüren behält das Aufspüren dieses Charakters aus dem Abschnitt Aufspüren."
  L["Main Tracking"] = "Haupt-Aufspüren"
  L["No forms yet"] = "Noch keine Gestalt"
  L["%s: %s"] = "%s: %s"
  L["form tracking: %s."] = "Aufspüren je Gestalt: %s."
  L["no form has its own tracking."] = "keine Gestalt hat ein eigenes Aufspüren."
  L["no form matches '%s'."] = "keine Gestalt passt zu „%s“."
  L["the tracking to keep on in a form, such as /at form cat humanoids"] = "das Aufspüren in einer Gestalt, etwa /at form katze humanoide"
end

-- The language in use: a code from LANGUAGES, or "auto" for the game's language.
local current = GetLocale()

function ns.SetLanguage(code)
  current = (code == nil or code == "auto") and GetLocale() or code
end

-- True when the addon shows another language than the game's, so the game's spell names don't
-- match it.
function ns.LanguageDiffers()
  return current ~= GetLocale() and not (current == "enUS" and GetLocale() == "enGB")
end

-- L["English text"] gives the text in the language in use, looked up each time, so a language
-- change applies at once.
ns.L = setmetatable({}, {
  __index = function(_, key)
    local strings = LOCALES[current]
    return strings and strings[key] or key
  end,
})

-- Every language's words for the gathering kinds, so /at track herbes works on any client.
ns.ALIASES = {}
for _, words in pairs(ALIASES) do
  for word, kind in pairs(words) do ns.ALIASES[word] = kind end
end