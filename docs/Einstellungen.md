[← Label Helper](../README.md) · [Versand](Versand.md) · [Produktetiketten](Produktetiketten.md)

# Einstellungen und Hilfe

Öffne **Einstellungen** in der Seitenleiste oder mit **⌘,**. Suche zum Beispiel nach „Kalibrierung“ oder „Backup“. Die Eingabetaste öffnet den ersten Treffer. **Zurück** führt zur vorherigen Ansicht.

[Profile](#firmen-und-profile) · [Bluetooth](#bluetooth) · [Papier](#papier-und-format) · [Schlüsselbund](#schlüsselbund) · [Updates](#updates) · [Datensicherung](#datensicherung)

## Firmen und Profile

Unter **Einstellungen → Firmen & Profile** kannst du eine Firma hinzufügen oder ein Profil importieren. Das erste Profil verwendet den bisherigen Datenordner und die vorhandenen Einstellungen. Wechsle oben in der Seitenleiste zwischen den Firmen.

| Je Firma | Gemeinsam auf dem Mac |
| --- | --- |
| Absender, Entwürfe, Produktkatalog, Druckaufträge, Briefmarken und Verlauf | Bluetooth-Verbindung, Browser-Erweiterung und App-Updates |
| [Etsy-Shop](etsy/README.md) und [DHL-Zugang](Versand.md#dhl-private-shipping) | Zugriff über dasselbe macOS-Benutzerkonto |

Kontrolliere vor jedem Import die aktive Firma. Die Shop-Notiz dient zur Orientierung. Beim Browser-Import mit mehreren Firmen bestätigst du das Zielprofil. CSV-Dateien gehören zur aktiven Firma.

**Profil exportieren** erstellt eine unverschlüsselte `.labelprofile`-Datei mit Kontaktdaten, Layouts, Druckeinstellungen, lokalem Katalog und gemerkten Zuordnungen. Bewahre sie privat auf. Ein Import legt eine neue Firma an.

Aufträge, Briefmarkenbestand, Verlauf, Zugangsschlüssel und die Freigabe für den DHL-Echtbetrieb bleiben vom Export ausgenommen. Für Aufträge nutze die [Datensicherung](#datensicherung) je Firma.

## Bluetooth

Wenn der RW403B fehlt, schalte Bluetooth am Mac ein und erlaube Label Helper den Zugriff. Stelle den eingeschalteten Drucker in die Nähe des Macs. Wähle **Drucker verbinden … → Drucker suchen**. Nach der ersten Verbindung versucht die App, den Drucker bei Neustarts oder kurzen Unterbrechungen erneut zu verbinden.

Unter **Einstellungen → Drucker → Bluetooth-Diagnose** findest du den Verbindungsstatus und ein kopierbares Diagnoseprotokoll.

## Papier und Format

Wähle unter **Einstellungen → Papier & Format** das eingelegte Material.

| Material | Format |
| --- | --- |
| Vorgestanzte Etiketten | 100 × 150, 100 × 50, 89 × 36, 70 × 36 oder 50 × 50 mm. Eigene Formate von 20–108 mm Breite und 15–300 mm Höhe. |
| 100-mm-Endlosrolle | Die Länge folgt dem Inhalt von Adresse oder Briefmarke. Paketlabel bleiben 100 × 150 mm. |

### Papiervorschub bei Endlosrollen prüfen

Für Bluetooth auf Endlosmaterial benötigt der RW403B Firmware **ab 1.1.49**. Bei älterer Firmware nutze den macOS-Druckdialog über USB. Die App ergänzt eine gestrichelte Schnittlinie mit 2 mm Rand. Schneide die Etiketten von Hand ab.

1. Öffne **Papiervorschub prüfen** und drucke zwei Testetiketten mit identischen Einstellungen.
2. Miss den Abstand zwischen den gestrichelten Schnittlinien und trage ihn in Millimetern ein.
3. Übernimm bei Bedarf die vorgeschlagene Papierzugabe und prüfe sie mit zwei weiteren Testetiketten. Das Druckbild behält seine Größe.

### Papier wird nicht erkannt

> [!WARNING]
> Die folgende FEED-Kalibrierung gilt nur für vorgestanzte Etiketten mit Lücken. Bei einer unmarkierten Endlosrolle nutze die Vorschubprüfung oben.

Die Meldung kommt vom Papierstatus des Druckers. Die Bluetooth-Verbindung besteht bereits.

1. Schalte den Drucker aus und entferne die Etiketten.
2. Halte **FEED** gedrückt, schalte den Drucker ein und lasse die Taste nach dem Signalton los.
3. Warte die Kalibrierung ab und starte den Drucker neu.
4. Lege mindestens acht zusammenhängende Etiketten gerade ein und schließe den Deckel.
5. Halte **FEED** bis zum Signalton gedrückt, damit der Drucker die Etikettenlücke erkennt.

Weitere Hinweise von MUNBYN zur [Sensorkalibrierung](https://support.munbyn.com/hc/en-us/articles/52525254689043-How-to-Fix-Red-Light-Paper-Recognition-Failure-via-Printer-Sensor-Calibration) und zur [Papiererkennung](https://support.munbyn.com/hc/en-us/articles/41520136801299-How-to-create-a-new-customized-label-size).

## Schlüsselbund

Label Helper speichert den Etsy-Zugang pro Firma im macOS-Schlüsselbund. Ist **Einstellungen → Etsy → Beim Öffnen von Versand neue Bestellungen abrufen** aktiviert, kann schon das Öffnen von **Versand** eine Abfrage für `de.nicosaia.MunbynLabeler.etsy.v3` auslösen. Nach einem Update kann macOS erneut um Erlaubnis bitten.

Prüfe, welche App den Zugriff anfordert. Bei einer unerwarteten Anfrage wähle **Nicht erlauben**. Das Passwort für den Schlüsselbund „Anmeldung“ entspricht üblicherweise deinem Mac-Anmeldepasswort. [Apple erklärt die Zugriffsoptionen](https://support.apple.com/de-de/guide/keychain-access/kyca1243/mac).

## Updates

- **App.** Unter **Einstellungen → Updates** siehst du Version, letzte erfolgreiche Suche und Protokoll. Standardmäßig prüft Sparkle beim Start und alle vier Stunden auf Updates. Heruntergeladene Updates werden beim Beenden mit **⌘Q** installiert. Das Schließen des Fensters lässt die App weiterlaufen. Während eines Drucks ist das Beenden gesperrt.
- **Manuell prüfen.** Wähle **Label Helper → Nach Updates suchen …**. Bei Bedarf kannst du nach dem Beenden die App in **Programme** durch die [neue Version](https://github.com/ni920/LabelHelper/releases/latest) ersetzen. Einstellungen, Briefmarken und Verlauf bleiben erhalten.
- **Browser.** Die App aktualisiert den eingerichteten Erweiterungsordner beim Start. **Einstellungen → Erweiterungen** zeigt die zuletzt vom Browser gemeldete Version. In Chrome lade die Etsy-Seite neu. In Safari füge die temporäre Erweiterung erneut hinzu. [Details zu Browser-Updates](../BrowserExtension/README.md#aktualisieren)

## Datensicherung

Unter **Einstellungen → Datensicherung** kannst du die lokalen Daten der aktiven Firma sichern und wiederherstellen. Vor der Wiederherstellung legt Label Helper eine zusätzliche Kopie des aktuellen Stands an. Nach der Wiederherstellung beendet sich die App.

**Beim Start einmal täglich lokal sichern** ist anfangs ausgeschaltet. Wenn du die Option aktivierst, bleiben die letzten sieben automatischen Kopien erhalten. Sie enthalten auch Empfängeradressen und Briefmarken. Über **Automatische Sicherungen anzeigen** öffnest du den zugehörigen Ordner.

## Deinstallation

Verschiebe **Label Helper.app** in den Papierkorb. Lokale Daten bleiben erhalten. Prüfe vor dem separaten Löschen für jede Firma **Einstellungen → Datensicherung → Datenordner anzeigen** und die automatischen Sicherungen.

| Daten | Speicherort unter `~/Library/Application Support/` |
| --- | --- |
| Erstes Profil | `LabelHelper/` |
| Automatische Sicherungen des ersten Profils | `LabelHelper-AutoBackups/` |
| Weitere Firmen und ihre Sicherungen | `LabelHelper-Firmen/` |
| Alter Kompatibilitätslink | `MunbynLabeler/` |
