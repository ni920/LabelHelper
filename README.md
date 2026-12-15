<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" alt="Label Helper App-Icon">
</p>

<h1 align="center">Label Helper</h1>

<p align="center">
  Etiketten für Briefe und Pakete auf dem Mac vorbereiten, prüfen und direkt
  auf einem MUNBYN RW403B drucken.
</p>

<p align="center">
  <a href="https://github.com/ni920/LabelHelper/releases/latest">
    <img src="https://img.shields.io/badge/Download-Latest_Release-2ea44f" alt="Aktuelles Release">
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14 oder neuer">
  <img src="https://img.shields.io/badge/Swift-5.10-F05138?logo=swift&logoColor=white" alt="Swift 5.10">
  <img src="https://img.shields.io/badge/Universal_2-arm64_%2B_x86__64-3572A5" alt="Apple Silicon und Intel">
</p>

**Label Helper** ist eine native macOS-App für Adressetiketten, DHL-Paketlabel
und Internetmarken. Sie verbindet sich per Bluetooth direkt mit dem
**MUNBYN RW403B**, zeigt vor jedem Druck die tatsächlichen 203-dpi-Rasterdaten
und verarbeitet alle Versanddaten lokal auf dem Mac.

> [!IMPORTANT]
> Label Helper ist ein privates, unabhängiges Projekt und kein offizielles
> Produkt von MUNBYN, Etsy, DHL oder der Deutschen Post. Bitte Adresse, Porto,
> Barcode, Format und Druckbild vor dem Versand immer selbst kontrollieren.

## Auf einen Blick

- **Direkter Bluetooth-Druck** ohne Cloud-Dienst oder Zwischenserver
- **Versandübersicht** für Briefe, Paketlabel und gespeicherte Entwürfe
- **Exakte Vorschau** der später übertragenen Schwarz-Weiß-Druckdaten
- **Etsy-Übernahme** per [Open API](docs/etsy/README.md), Browser-Erweiterung oder CSV-Import
- **Vorgestanzte Etiketten und 100-mm-Endlosrollen**
- **Universal-2-App** für Apple Silicon und Intel-Macs
- **Automatische Updates** über den integrierten Sparkle-Updater

## Firmen und Druckprofile

Über **Einstellungen** in der Seitenleiste oder **⌘,** öffnest du die Einstellungen im Hauptfenster. Du kannst nach Begriffen wie „Kalibrierung“ oder „Backup“ suchen. Mit der Eingabetaste öffnest du den ersten Treffer. **Zurück** führt zur vorherigen Ansicht.

Unter **Einstellungen → Firmen & Profile** verwaltest du getrennte Arbeitsbereiche. Das erste Profil verwendet den vorhandenen Datenordner und die bisherigen Einstellungen. Weitere Firmen haben eigene Datenordner, Entwürfe, Produktkataloge, Druckaufträge, Briefmarken und Verläufe. Der Mac, die Bluetooth-Verbindung, die Browser-Erweiterung und die App-Updates werden gemeinsam genutzt. Die Trennung ist organisatorisch. Alle Profile sind für denselben macOS-Benutzer zugänglich.

Oben in der Seitenleiste wechselst du die Firma. Kontrolliere beim Import die aktive Firma. Die Etsy-Shop-Bezeichnung dient zur Orientierung. Beim Browser-Import mit mehreren Firmen bestätigst du das Zielprofil. CSV-Dateien gehören zur aktiven Firma. Unter **Einstellungen → Etsy** kannst du pro Firma einen eigenen Etsy-Shop über die [Etsy Open API](docs/etsy/README.md) verbinden. Der Zugriff ist auf das Lesen von Bestellungen beschränkt.

**Profil exportieren** speichert eine unverschlüsselte `.labelprofile`-Datei mit Kontaktdaten, Layouts, Druckeinstellungen, lokalem Produktkatalog und gemerkten Zuordnungen. Bewahre sie privat auf. Ein Import legt eine neue Firma an. Kundendaten aus Aufträgen, Briefmarkenbestand, Verlauf, Schlüssel und die Freigabe für den DHL-Echtbetrieb werden nicht übertragen. Für Aufträge nutze die separate Datensicherung der jeweiligen Firma.

Der unter **Einstellungen → Absender** gespeicherte Absender dient als Standardhersteller. Ein bereits eingetragener Hersteller hat Vorrang. Mit **Absender verwenden** entfernst du eine abweichende Angabe. Der **Designer → Produktetikett** zeigt eine Beispielvorschau. Der Ausdruck `Keramik (\w+)` extrahiert aus „Keramik Tasse“ den Namen „Tasse“. Die Vorlage `ART-{NAME:3}-{VARIANTE:2}` ergibt mit der Variante „Blau“ den Vorschlag `ART-TAS-BL`. Prüfe neue Vorschläge vor der Übernahme auf Eindeutigkeit. Gemerkte Zuordnungen und der Katalog haben Vorrang.

## DHL Private Shipping · experimentell

1. Richte unter **Einstellungen → DHL** pro Firma einen eigenen [DHL-Entwicklerzugang für Private Shipping](https://developer.dhl.com/api-reference/dhl-parcel-de-private-shipping-post-parcel-germany) ein. Schlüssel werden im macOS-Schlüsselbund nach Firma und Umgebung getrennt. Das Passwort für das DHL-Kundenkonto gehört nicht in das Schlüsselfeld.
2. Beginne in der **Sandbox**. **DHL-Paket → Produkte laden** ruft den aktuellen Katalog ab. Der Testwarenkorb verwendet Beispieldaten. Für die Test-Bezahlseite gelten die Zugangsbedingungen von DHL.
3. Im freigeschalteten **Echtbetrieb** wählst du im Versand eine Bestellung, prüfst beide Anschriften, die E-Mail-Adresse und ein einfaches deutsches Inlandsprodukt ohne Zusatzleistungen. Unterstützt sind deutsche Hausanschriften ohne Zusatzzeile. Nach Bestätigung übermittelt die App die Daten an DHL und wählt die Bestellung im Brief-Sammeldruck ab. Die endgültige Prüfung von Konto, Gewicht, Maßen und Preis sowie die Bezahlung erfolgen bei DHL im Browser.
4. Öffne anschließend die bezahlte PDF-Datei in **DHL-Paket** oder rufe sie mit einer vorhandenen PAKID im Echtbetrieb ab. Vergleiche die Adresse vor dem Druck. Der Zahlungseingang wird nicht automatisch erfasst. Eine Warenkorbanfrage ist keine Kaufbestätigung. Vor einem erneuten Versuch bitte zuerst bei DHL prüfen, ob der Kauf bereits erfolgt ist.

Für den PDF-Import brauchst du keinen API-Zugang. Die API-Integration wurde mit Beispieldaten getestet. Die Live-Freigabe und ein registrierter Zahlungs-Callback sind nicht Bestandteil der App.

## Installation

**Voraussetzungen:** macOS 14 oder neuer, Bluetooth und ein MUNBYN RW403B.

1. Im [aktuellen GitHub Release](https://github.com/ni920/LabelHelper/releases/latest)
   `LabelHelper-universal.zip` herunterladen.
2. Das Archiv entpacken und **Label Helper.app** nach **Programme** ziehen.
3. Die App öffnen und beim ersten Druckerversuch den Bluetooth-Zugriff erlauben.

Die App benötigt keinen Installer und richtet keine Systemerweiterung oder
Hintergrunddienste ein.

<details>
<summary><strong>macOS blockiert den ersten Start?</strong></summary>

Die Release-App ist derzeit nicht von Apple notarisiert. Wenn sie aus einer
vertrauenswürdigen Quelle stammt:

1. Einmal versuchen, **Label Helper.app** zu öffnen.
2. **Systemeinstellungen → Datenschutz & Sicherheit** öffnen.
3. Im Abschnitt **Sicherheit** bei Label Helper auf **Dennoch öffnen** klicken.
4. Die Rückfrage mit **Öffnen** bestätigen.

Apple beschreibt den Vorgang unter
[Sicher Apps auf dem Mac öffnen](https://support.apple.com/de-de/102445).

</details>

### Updates und Deinstallation

Unter **Einstellungen → Updates** siehst du die installierte App-Version, die letzte erfolgreiche Suche und das Prüfprotokoll. Standardmäßig sucht Label Helper beim Start und anschließend alle vier Stunden nach neuen Versionen. Sparkle lädt sie im Hintergrund und installiert sie beim Beenden mit ⌘Q. Das Schließen des Fensters lässt die App weiterlaufen. Während eines laufenden Drucks ist das Beenden gesperrt. **Label Helper → Nach Updates suchen …** startet eine manuelle Prüfung.
Falls ein manuelles Update nötig ist, die neue App einfach über die vorhandene
Version im Programme-Ordner kopieren. Einstellungen, Briefmarkenbestand und
Druckhistorie bleiben erhalten.

Unter **Label Helper → Einstellungen → Datensicherung** lässt sich der
vollständige lokale Datenbestand sichern und wiederherstellen. Vor jeder
Wiederherstellung legt Label Helper automatisch eine zusätzliche
Sicherheitskopie des aktuellen Stands an und beendet sich anschließend.

Optional erstellt die App beim ersten Start des Tages eine lokale Sicherung und behält die letzten sieben automatischen Kopien in `~/Library/Application Support/LabelHelper-AutoBackups/`. Sie enthalten auch Empfängeradressen und Briefmarken. Die Option ist zunächst ausgeschaltet. Beim Löschen deiner Daten diesen Ordner mit berücksichtigen.

Zum Deinstallieren **Label Helper.app** in den Papierkorb verschieben. Lokale
App-Daten bleiben dabei unter
`~/Library/Application Support/LabelHelper/` gespeichert und können bei Bedarf
separat gelöscht werden. Der alte Pfad
`~/Library/Application Support/MunbynLabeler/` bleibt als Kompatibilitätslink
erhalten.

## Erster Druck

1. Den RW403B einschalten und in die Nähe des Macs stellen.
2. In Label Helper **Drucken → Geräte suchen** öffnen.
3. Den Drucker auswählen und auf **Drucker verbunden** warten.
4. Material und Etikettenformat wählen.
5. Mit **Testetikett** Druckbild und Papiererkennung prüfen.

Nach der ersten erfolgreichen Verbindung merkt sich die App den Drucker und
verbindet ihn nach Neustarts oder kurzen Unterbrechungen automatisch wieder.

## Versand vorbereiten

Unter **Versand** kannst du einen Brief vorbereiten, ein DHL-PDF öffnen oder
einen gespeicherten Entwurf fortsetzen. Die Browser-Erweiterung übergibt
Etsy-Bestellungen direkt an Label Helper.

| Aufgabe | Ablauf |
| --- | --- |
| **Brief** | Empfänger und vorausgewähltes Porto neben der Etikettenvorschau prüfen. Bei Bedarf Adresse oder Frankierung bearbeiten. |
| **Paket** | DHL-PDF importieren. Empfänger, Sendungsnummer und den 100 × 150-mm-Ausschnitt gemeinsam prüfen. Bei fehlender Erkennung ein anderes PDF öffnen. |
| **Briefmarken** | PDF-Bündel importieren, verfügbare Marken auswählen, platzsparendes Layout prüfen und drucken |
| **Eigene Datei** | PDF, PNG oder JPEG importieren und proportional in das gewählte Format einpassen |

Gedruckt wird über die Druckaktion in der Vorschau. Bei einem fehlenden
Drucker kannst du ihn dort verbinden. Nach dem Druck sind die verfügbaren
Sendungsnummern, **Neuer Versand** und der **Label-Verlauf** direkt erreichbar.
Bereits vorbereitete Aufträge behalten ihr
gespeichertes Format, auch wenn die Voreinstellung später geändert wird.

### Produktetiketten

1. Rufe im Versand über **Etsy abrufen** neue Bestellungen ab, sende die Bestellung aus Etsy mit **An Label Helper senden** oder importiere eine Etsy-CSV mit Adresse, Artikelname, Menge und Varianten.
2. Wähle im **Versand** die gewünschte Bestellung aus. **Produktetiketten** übernimmt diese Auswahl direkt. Du kannst oben die Bestellung wechseln.
3. Ohne Profil erscheinen Artikelname und Optionen als Vorschlag. Bestätige die Angaben einmal mit **Übernehmen & merken**. Bei bekannten Artikeln stehen Produktname, Variante, Typcode und Menge bereits fest. Die App zeigt zuerst die nächste unklare Position. **Übernehmen** gilt für diese Bestellung. **Übernehmen & merken** speichert auf diesem Mac Name, Variante und Typcode für denselben Artikeltitel mit denselben Optionen. **Vergessen** entfernt die Zuordnung. Die Menge kommt aus der aktuellen Bestellung.
4. Der Absender ist als Hersteller voreingestellt. Format, abweichender Hersteller und optionale Kontaktdaten bleiben pro Firma gespeichert. Prüfe die **Druckliste** und den Typcode (etwa `ART-01`) vor dem Druck.

Im **Versand** springst du über **Produktetiketten** neben der Bestellnummer direkt zur Vorschau. Klicke einen Artikel an, um sein Etikett zu sehen. Bei vollständigen Angaben kannst du die Produktetiketten der Bestellung dort gemeinsam drucken.

Im **Designer → Produktetikett** kannst du Felder verschieben und die Schriftgröße ändern. Bei automatischer Höhe folgt das Feld dem Text darüber. Ein vertikales Verschieben setzt seine Höhe fest. Die Positionen werden je Firma und Papiergröße gespeichert und beim Profilexport mitgenommen. Die App prüft jedes Etikett vor dem Druck auf Überlappungen und Platzmangel.

Ohne aktiven Katalog kannst du dort **Regex-Treffer automatisch für den Druck übernehmen** einschalten. Dazu müssen Regex und Typcode-Vorlage ausgefüllt sein. Bei unterschiedlichen erkannten Produkten mit demselben generierten Code in einer Bestellung ist eine Prüfung erforderlich. Die App startet den Druck erst auf Klick.

Unter **Einstellungen → Papier & Format → Papiervorschub prüfen** kannst du bei Endlosrollen zwei Testetiketten mit identischen Einstellungen ausgeben. Miss den Abstand der gestrichelten Schnittlinien und trage ihn in Millimetern ein. Der Vorschlag passt die Papierzugabe an. Prüfe das Ergebnis mit zwei weiteren Testetiketten. Die App skaliert das Druckbild dabei nicht.

Fehlen Artikeldaten, öffne die Bestelldetails in Etsy und übernimm sie erneut.
Eine reine Adressdatei liefert keine Produkte. Unklare Mengen musst du bestätigen.
Der Sammeldruck benötigt eine Etsy-Bestellnummer. Bei Endlosrollen ohne passende Bluetooth-Unterstützung öffnet die App den macOS-Druckdialog für USB. Jede bestellte Einheit hat bereits eine eigene Seite. Wähle alle Seiten und eine Kopie.
Er prüft vorab alle Positionen und ist auf 100 Etiketten pro Bestellung begrenzt.
Bei Fehlern stoppt er und protokolliert die bestätigten Ausgaben. Ein erneuter
Druck erfordert eine Freigabe. Porto und Versandetiketten bleiben separat.

### Optionales Produktprofil

Unter **Einstellungen → Produktkatalog** öffnest du den Profilordner. Speichere dort eine `Produktprofil.json` und klicke **Neu laden**. Ohne Datei funktioniert die App mit freien Eingaben. Beispiel für einen lokalen Katalog

```json
{"name":"Keramik","prefix":"ART","products":[{"name":"Tasse","code":"TAS"}],
 "variants":[{"name":"Rot","code":"R","aliases":["Rubin"]}],"exclusions":["Set"]}
```

„Tasse Rubin“ ergibt `ART-TAS-R`. Mehrdeutige Treffer erfordern eine Bestätigung. Verwende für unterschiedliche Shops unterschiedliche Profilnamen. Gemerkte Zuordnungen sind an den Profilnamen gebunden.

### Etiketten und Endlosrollen

| Material | Verhalten |
| --- | --- |
| **Vorgestanzte Etiketten** | Voreinstellungen für 100 × 150, 100 × 50, 89 × 36, 70 × 36 und 50 × 50 mm sowie eigene Formate von 20–108 mm Breite und 15–300 mm Höhe |
| **100-mm-Endlosrolle** | Adressen und Briefmarken erhalten automatisch die passende Länge; Paketlabel bleiben 100 × 150 mm |

Endlosetiketten erhalten unter dem Inhalt eine gestrichelte Schnittlinie auf
2 mm zusätzlichem Rand. Der RW403B besitzt keinen automatischen Schneider.
Adress- und Briefmarkenetiketten werden unabhängig voneinander gekürzt, ohne
Text, Porto oder Barcodes zu skalieren oder abzuschneiden.

Bluetooth-Druck auf Endlosmaterial benötigt eine vom Drucker gemeldete Firmware
ab **1.1.49**. Bei älterer Firmware bleibt der macOS-Systemdruck über USB die
Alternative. Die normale FEED-Kalibrierung für Lückenetiketten darf nicht mit
einer unmarkierten Endlosrolle gestartet werden.

### Briefmarken und Label-Verlauf

Mehrseitige Internetmarken-PDFs der Deutschen Post können als Bündel importiert
werden. Label Helper:

- druckt Marken in Originalgröße und verteilt sie platzsparend auf Etiketten,
- erkennt erneut importierte Marken und behält ihren lokalen Druckstatus,
- zeigt die vollständige Sendungsnummer mit Kopierfunktion,
- markiert unterbrochene Drucke zur manuellen Prüfung und
- verwaltet verfügbare, gedruckte und nach Fehldruck freigegebene Marken.

Bei **Adresse + Briefmarke** druckt die App zuerst die Adresse und danach die
reservierte Marke. Der Label-Verlauf speichert Empfänger, Etsy-Bestellnummer,
Marke, Sendungsnummer und Druckfortschritt. Abgeschlossene Briefe können mit
**Nur Adresse**, **Nur Briefmarke** oder **Adresse und Briefmarke** erneut
geöffnet werden.

Paketlabel erscheinen ebenfalls im **Label-Verlauf**. Solange die zugehörigen Druckdateien vorhanden sind, lassen sich vorbereitete Aufträge dort wieder öffnen. Aus DHL-PDFs werden
Empfänger, Adresse, Produkt, Sendungsnummer und Warenkorb-Nr. automatisch
ausgelesen. Über **Verlauf exportieren …** lässt sich der gesamte Verlauf als
CSV-Datei für Excel oder Numbers speichern. In der Seitenleiste findest du **Druckaufträge** und **Designer**. Im Designer kannst du das Aussehen neuer Adressetiketten und die Position der Briefmarke mit
Live-Vorschau anpassen. Dort lassen sich Adresse und Briefmarke auch auf einem
gemeinsamen Etikett drucken, sodass die Marke nicht ausgeschnitten werden muss.

> [!WARNING]
> Eine Briefmarke darf nur für eine Sendung verwendet werden. Vernichte den
> unbrauchbaren Ausdruck, bevor du die Briefmarke erneut druckst.

## Sammeldruck für Etsy-Briefe

Markiere die gewünschten Bestellungen in der Etsy-Übersicht und klicke auf **zum Sammeldruck**. Falls die Erweiterung zuerst Bestelldetails nachlädt, bestätige die Übergabe mit einem zweiten Klick. Label Helper öffnet die Sammlung zur Prüfung. Beim Einzelimport aus dem Browser fügt **Zum Sammeldruck** die Bestellung zur lokalen Sammlung hinzu. In einer Etsy-CSV lassen sich mehrere Bestellungen per ⌘-Klick oder **Alle auswählen** übernehmen. Unter **Versand** kannst du einzelne Briefe per Häkchen auswählen. Rechts siehst du die Druckvorschau und kannst die Empfängeradresse aufklappen, korrigieren und den Packhinweis ändern. Wenn eine Suche ausgewählte Briefe ausblendet, lösche die Suche vor dem Drucken. Bereits gedruckte Bestellungen mit bekannter Bestellnummer sind im Sammeldruck gesperrt. Nutze zum Nachdruck den **Label-Verlauf**.

Bei frankierten Briefen wählst du das Porto pro Brief. Jede Bestellung erhält eine eigene Marke dieser Portostufe. **Nach diesem Brief anhalten** lässt den aktuellen Brief fertig werden. Nach einer Unterbrechung bleiben offene Bestellungen gesammelt. Einen bereits gestarteten Brief kannst du im Label-Verlauf prüfen.

## Etsy-Browser-Erweiterung

Die Erweiterung ergänzt geöffnete Etsy-Bestellungen um **An Label Helper
senden**. Die Erweiterung übergibt Bestellnummer, Empfängeradresse und verfügbare Artikel mit Menge und Variante lokal über den App-Link `munbyn-labeler://etsy-order`. Bei Briefen auf Endlosrolle erscheint der Packhinweis unter der Schnittlinie. In der Briefvorschau kannst du ihn ändern, ergänzen oder leeren.

### Einfacher Einstieg ab Version 0.8.6

1. **Label Helper.app** aus `LabelHelper-universal.zip` nach **Programme** ziehen
   und öffnen. Nutze das [aktuelle Release](https://github.com/ni920/LabelHelper/releases/latest).
2. **Hilfe → Browser-Erweiterung einrichten …** wählen. Derselbe Einstieg steht
   unter **Einstellungen → Erweiterungen → Browser einrichten …** zur Verfügung.
3. **Chrome** oder **Safari** wählen. Die Hilfe führt durch fünf einzelne Schritte:
   Dateien vorbereiten, Browser vorbereiten, Erweiterung hinzufügen, Etsy-Zugriff
   erlauben und eine Bestellung übernehmen.

Die Erweiterung ist in der App enthalten. **Kein zusätzlicher ZIP-Download,
kein Quellcode und kein Terminal nötig**, wenn du die App-Einrichtung verwendest.
Die App bereitet nur die Dateien vor. Installation, Website-Zugriff und die
abschließende Adressübernahme bestätigst du selbst in der Hilfe und im Browser.
**Zurück** wiederholt einen Schritt; **Ordnerpfad kopieren** und **Ordner anzeigen**
helfen bei der Auswahl des richtigen Verzeichnisses.

| Browser | Installation und Grenze |
| --- | --- |
| **Chrome** | Auf `chrome://extensions/` den Entwicklermodus aktivieren und den vorbereiteten Ordner über **Entpackte Erweiterung laden** auswählen. Den Ordner dauerhaft behalten. |
| **Safari** | Falls vorhanden, unter **Einstellungen → Entwickler → Temporäre Erweiterung hinzufügen …** den Ordner auswählen. Diese Installation endet beim Beenden von Safari oder nach 24 Stunden. |

Danach die Erweiterung aktivieren, `etsy.com` den Zugriff erlauben, Etsy neu laden
und die Details einer Bestellung mit sichtbarer Versandadresse öffnen. Der
Button **An Label Helper senden** erscheint unten rechts auf der Etsy-Seite.
Nach dem Bestätigen des App-Links die Adresse in Label Helper kontrollieren.
**Für diesen Test muss nichts gedruckt und kein Porto gekauft werden.**

Wer manuell installieren möchte, lädt zusätzlich
`LabelHelper-Browser-Extension.zip`, entpackt es und wählt den Ordner
**BrowserExtension** mit `manifest.json`. Das App-ZIP und **Source code** sind
keine installierbare Browser-Erweiterung.

Eine dauerhaft verteilbare Safari-Erweiterung benötigt eine separat verpackte
und signierte Container-App. Diese wird derzeit nicht als Download geliefert.
Der lokale Xcode-Aufbau ist ein Entwicklungsweg und setzt vollständiges Xcode
sowie passende Signierung voraus; unsignierte Aufbauten benötigen nach einem
Safari-Neustart erneut die Entwicklerfreigabe.

Die [Schritt-für-Schritt-Anleitung](BrowserExtension/README.md) beschreibt Chrome,
Safari, die manuelle ZIP-Installation, Updates und typische Fehler getrennt.
Seit 0.12.0 aktualisiert die App den eingerichteten Erweiterungsordner beim Start. In Chrome ist beim Wechsel von einer Version vor 0.8.0 einmal **Neu laden** unter `chrome://extensions/` nötig. Danach prüft die Erweiterung beim Öffnen und Aktivieren einer Etsy-Bestellseite, ob eine neuere lokale Version vorliegt. Eine geöffnete Seite aktualisierst du nach dem Wechsel selbst mit ⌘R. In Safari musst du die temporäre Erweiterung erneut hinzufügen. Die Anzeige unter **Einstellungen → Erweiterungen** bezieht sich auf die letzte erfolgreiche Übergabe aus dem jeweiligen Browser.

## Fehlerbehebung## Fehlerbehebung

### „Papier wird nicht erkannt“

Die Bluetooth-Verbindung funktioniert bereits; die Meldung stammt vom
Papierstatus des Druckers.

1. Drucker ausschalten und Etiketten entfernen.
2. **FEED** gedrückt halten, Drucker einschalten und die Taste nach dem Signalton
   loslassen.
3. Die automatische Kalibrierung vollständig abwarten und den Drucker neu starten.
4. Mindestens acht zusammenhängende Etiketten gerade einlegen und den Deckel schließen.
5. **FEED** bis zum Signalton halten, damit der Drucker die Etikettenlücke lernt.

Offizielle Hinweise:
[Sensorkalibrierung](https://support.munbyn.com/hc/en-us/articles/52525254689043-How-to-Fix-Red-Light-Paper-Recognition-Failure-via-Printer-Sensor-Calibration)
und
[Etikettengröße/Papiererkennung](https://support.munbyn.com/hc/en-us/articles/41520136801299-How-to-create-a-new-customized-label-size).

### Drucker wird nicht gefunden

- Bluetooth in macOS einschalten und den Zugriff für Label Helper erlauben.
- Den Drucker nah am Mac einschalten und erneut **Geräte suchen** wählen.
- Unter **Label Helper → Einstellungen → Drucker → Bluetooth-Diagnose** den Verbindungsstatus und
  das kopierbare Diagnoseprotokoll prüfen.

## Entwicklung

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

Lokale Builds werden standardmäßig ad hoc signiert. Eine vorhandene feste
Signieridentität kann so verwendet werden:

```bash
LABEL_HELPER_CODE_SIGN_IDENTITY='Name der Signieridentität' \
  ./script/build_and_run.sh build
```

Die GitHub-Actions-Workflows bauen und prüfen die Universal-App, testen die
Drucklayouts und paketieren App sowie Browser-Erweiterung. Ein `v*`-Tag erzeugt
ein GitHub Release mit ZIP-Archiven, Prüfsummen und signiertem Update-Feed.

<details>
<summary><strong>Kompatibilitätskennungen für Mitwirkende</strong></summary>

Bestehende lokale Daten werden beim ersten Start sicher aus
`~/Library/Application Support/MunbynLabeler/` nach
`~/Library/Application Support/LabelHelper/` verschoben. Ein symbolischer Link
am alten Pfad hält ältere Installationen und bereits geladene
Browser-Erweiterungen kompatibel. Wenn beide Ordner unterschiedliche Daten
enthalten, führt die App nichts automatisch zusammen und zeigt stattdessen
einen Hinweis.

Einige weitere historische Kennungen bleiben für bestehende Installationen
absichtlich unverändert:

- Bundle-ID: `de.nicosaia.MunbynLabeler`
- Datenspeicher: `~/Library/Application Support/LabelHelper/`
- Alter Datenpfad: `~/Library/Application Support/MunbynLabeler/` (Kompatibilitätslink)
- App-Link: `munbyn-labeler://etsy-order`
- Safari-Erweiterung: `de.nicosaia.MunbynLabeler.EtsyExtension`

Die verbliebenen historischen Werte sollten nur zusammen mit einer vollständigen
Migration geändert werden. Repository, Swift-Package, Target und ausführbare
Datei heißen **LabelHelper**; das App-Paket heißt **Label Helper.app**.

</details>

## Haftungsausschluss

Die Software wird unentgeltlich und ohne Zusicherung bestimmter Eigenschaften
bereitgestellt. Die Nutzung erfolgt auf eigene Gefahr. Es wird insbesondere
keine Gewähr für Fehlerfreiheit, dauerhafte Verfügbarkeit,
Gerätekompatibilität, korrekte Adressübernahme, passende Etikettenmaße,
ausreichende Druckqualität oder die Annahme und Zustellung einer Sendung
übernommen.

Soweit gesetzlich zulässig, ist die Haftung des Autors für Schäden aus Nutzung
oder Nichtverfügbarkeit ausgeschlossen. Das gilt nicht bei Vorsatz oder grober
Fahrlässigkeit, Schäden an Leben, Körper oder Gesundheit, der Verletzung
wesentlicher Vertragspflichten, zwingender gesetzlicher Haftung oder einer
ausdrücklich übernommenen Garantie. Bei leicht fahrlässiger Verletzung
wesentlicher Vertragspflichten ist die Haftung auf den vertragstypischen,
vorhersehbaren Schaden begrenzt.

Dieser Hinweis ersetzt keine individuelle Rechtsberatung.
