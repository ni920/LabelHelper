[← Label Helper](../README.md)

# Entwicklung

## App bauen und testen

Das Projekt ist ein Swift Package mit einer nativen SwiftUI-App. Der
vollständige Build erzeugt eine Universal-2-App inklusive Sparkle und
Browser-Erweiterung.

```bash
# App bauen und starten
./script/build_and_run.sh

# App nur bauen
./script/build_and_run.sh build

# Architekturen, Signatur und lokalen Start prüfen
./script/build_and_run.sh verify

# Protokoll- und Core-Selbsttests
swift run LabelCoreSelfTest

# Gerenderte Adress-, Briefmarken- und Payload-Geometrie prüfen
bash script/test_print_layout.sh
```

Die fertige App liegt unter `dist/Label Helper.app`. Für einen einfachen
SwiftPM-Entwicklungsstart stehen außerdem `swift build --product LabelHelper`
und `swift run LabelHelper` zur Verfügung.

Die Tests der Browser-Erweiterung laufen mit Node.js über `node --test BrowserExtension/tests/*.test.js`.

## Signierung und Releases

Lokale Builds werden standardmäßig ad hoc signiert. Für eine feste Signatur übergibst du den Namen deiner Signieridentität beim Build.

```bash
LABEL_HELPER_CODE_SIGN_IDENTITY='Name der Signieridentität' \
  ./script/build_and_run.sh build
```

Die GitHub-Actions-Workflows bauen und prüfen die Universal-App, testen die
Drucklayouts und paketieren App sowie Browser-Erweiterung. Ein `v*`-Tag erzeugt
ein GitHub Release mit ZIP-Archiven, Prüfsummen und signiertem Update-Feed.

## Kompatibilitätskennungen

Bestehende lokale Daten werden beim ersten Start sicher aus
`~/Library/Application Support/MunbynLabeler/` nach
`~/Library/Application Support/LabelHelper/` verschoben. Ein symbolischer Link
am alten Pfad hält ältere Installationen und bereits geladene
Browser-Erweiterungen kompatibel. Wenn beide Ordner unterschiedliche Daten
enthalten, führt die App nichts automatisch zusammen und zeigt stattdessen
einen Hinweis.

Behalte bei Änderungen die folgenden Kennungen für bestehende Installationen bei.

- Bundle-ID: `de.nicosaia.MunbynLabeler`
- Datenspeicher: `~/Library/Application Support/LabelHelper/`
- Alter Datenpfad: `~/Library/Application Support/MunbynLabeler/` (Kompatibilitätslink)
- App-Link: `munbyn-labeler://etsy-order`
- Safari-Erweiterung: `de.nicosaia.MunbynLabeler.EtsyExtension`

Die verbliebenen historischen Werte sollten nur zusammen mit einer vollständigen
Migration geändert werden. Repository, Swift-Package, Target und ausführbare
Datei heißen **LabelHelper**. Das App-Paket heißt **Label Helper.app**.
