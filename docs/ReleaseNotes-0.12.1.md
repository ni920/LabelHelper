# Label Helper 0.12.1

Diese Version enthält die neue Versandansicht und die Updateverwaltung. Die Hauptansicht wurde für den Build mit Xcode 26.3 in kleinere SwiftUI-Komponenten aufgeteilt.

## Versand und Sammeldruck

Bestellungen, Adresskorrekturen, Packhinweise und Druckvorschau stehen jetzt im Hauptfenster. Du kannst einzelne Briefe an- und abwählen. Die Auswahl bleibt nach dem Beenden erhalten. Bereits gedruckte Bestellungen mit bekannter Bestellnummer werden im Sammeldruck übersprungen.

Die Seitenleiste führt direkt zu Druckaufträgen, Verlauf und Designer. Der Verlauf zeigt Gesamtzahlen und das Briefporto abgeschlossener frankierter Briefe. Vor dem Sammeldruck warnt die App bei knappem Markenbestand.

## Updates und Erweiterungen

Die doppelte Updateprüfung beim Start ist behoben. Unter **Updates & Erweiterungen** kannst du die automatische Suche und die Installation beim Beenden steuern und das Protokoll einsehen. Die automatische Suche läuft beim Start und anschließend alle vier Stunden. Während eines Drucks bleibt die App geöffnet.

Die App aktualisiert den eingerichteten Etsy-Erweiterungsordner beim Start auf Version 0.8.0.

- **Chrome** · Beim Wechsel von einer älteren Erweiterung einmal unter `chrome://extensions/` auf **Neu laden** klicken und die Etsy-Seite aktualisieren. Danach prüft die Erweiterung im Entwicklermodus beim Öffnen oder Aktivieren der Bestellseite den lokalen Versionsstand und lädt sich bei Bedarf neu.
- **Safari** · Die temporäre Erweiterung erneut hinzufügen. Für eine dauerhaft signierte Safari-Version ist weiterhin eine separate Apple-Verteilung erforderlich.
- Eine manuell entpackte ZIP-Kopie außerhalb des App-Ordners musst du selbst aktualisieren.

## Datensicherung

Unter **Einstellungen → Allgemein** kannst du eine tägliche lokale Sicherung beim Start einschalten. Die letzten sieben automatischen Sicherungen bleiben erhalten. Sie enthalten auch Adressen und Briefmarken.
