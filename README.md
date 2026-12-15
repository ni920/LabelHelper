<p align="center">
  <img src="Resources/AppIcon-1024.png" width="92" alt="">
</p>

<h1 align="center">Label Helper</h1>

<p align="center">
  Briefe, DHL-Pakete und Produktetiketten auf dem Mac vorbereiten und mit dem MUNBYN RW403B drucken.
</p>

<p align="center">
  <a href="https://github.com/ni920/LabelHelper/releases/latest/download/LabelHelper-universal.zip"><strong>App herunterladen (ZIP)</strong></a>
  · <a href="#schnellstart">Schnellstart</a>
  · <a href="#anleitungen">Anleitungen</a>
  · <a href="https://github.com/ni920/LabelHelper/releases/latest">Neueste Version und Prüfsummen</a>
</p>

<p align="center">
  macOS 14 oder neuer · Apple Silicon und Intel · Bluetooth
</p>

## Schnellstart

Für den ersten Druck brauchst du nur die App und den Drucker. Etsy und DHL kannst du später einrichten.

1. **Installieren.** Entpacke `LabelHelper-universal.zip`, ziehe **Label Helper.app** nach **Programme** und öffne die App.
2. **Einrichten.** Trage unter **Einstellungen → Absender** deine Adresse ein. Wähle unter **Papier & Format** die eingelegten Etiketten oder die 100-mm-Endlosrolle.
3. **Verbinden.** Schalte den RW403B ein. Öffne im **Versand** oben rechts **Drucker verbinden … → Drucker suchen**. Erlaube Bluetooth und klicke beim passenden Gerät auf **Verbinden**.
4. **Testen.** Wähle **Drucker verbunden → Testetikett drucken**. Prüfe Druckbild und Papiervorschub. Die App merkt sich den Drucker für den nächsten Start.

<details>
<summary>macOS blockiert den ersten Start?</summary>

Die App ist derzeit nicht von Apple notarisiert. Prüfe zuerst, ob du sie aus dem [offiziellen Projekt-Release](https://github.com/ni920/LabelHelper/releases/latest) geladen hast. Wenn du der Quelle vertraust, versuche die App einmal zu öffnen. Wähle dann **Systemeinstellungen → Datenschutz & Sicherheit → Dennoch öffnen** und bestätige mit **Öffnen**.

[Apple erklärt die Sicherheitsabfrage](https://support.apple.com/de-de/102445).

</details>

## Versand

| Was möchtest du drucken? | So startest du |
| --- | --- |
| Brief | **Neuer Brief** (⌘N) wählen, Empfänger und Porto in der Vorschau prüfen. |
| DHL-Paketlabel | Über **DHL-PDF …** ein vorhandenes Label öffnen. Dafür brauchst du keinen API-Zugang. |
| Internetmarken | Über **Importieren → Briefmarken-PDF öffnen …** ein Bündel laden und Marken auswählen. |
| Produktetiketten | Eine Bestellung auswählen, **Produktetiketten** öffnen und die Druckliste prüfen. |
| Eigene PDF- oder Bilddatei | Über **Importieren → PDF oder Bild öffnen …** eine PDF-, PNG- oder JPEG-Datei laden. |

![Versand mit einer Beispielbestellung, Auswahl der Versandart und Vorschau der Produktetiketten](docs/bilder/versand.png)

## Etsy-Bestellungen übernehmen

- **Direkt in der App.** [Etsy-Shop verbinden](docs/etsy/README.md) und unter **Versand → Etsy abrufen** Bestellungen laden. Das geht auf Wunsch automatisch beim Öffnen von **Versand**. Du brauchst eine freigeschaltete Etsy-App.
- **Im Browser.** Unter **Einstellungen → Erweiterungen** die [mitgelieferte Erweiterung einrichten](BrowserExtension/README.md). In Chrome oder Safari **An Label Helper senden** wählen.
- **Aus einer Datei.** Unter **Versand → Etsy-CSV …** eine Datei öffnen und die Bestellungen auswählen.

Für Browser und CSV brauchst du keinen API-Schlüssel. Prüfe bei jeder Bestellung die **Versandart**. Nur Briefe kommen in den Sammeldruck. Bei Paketen führt **DHL-Paket vorbereiten** zum Paketversand.

## Anleitungen

| Thema | Direkt zur Anleitung |
| --- | --- |
| Versand | [Briefe im Sammeldruck](docs/Versand.md#sammeldruck) · [DHL Private Shipping (experimentell)](docs/Versand.md#dhl-private-shipping) · [Nachdruck und Verlauf](docs/Versand.md#label-verlauf) |
| Produktetiketten | [Artikel zuordnen](docs/Produktetiketten.md) · [Namen filtern und Typcodes erzeugen](docs/Produktetiketten.md#produktname-und-typcode) · [Produktkatalog](docs/Produktetiketten.md#produktkatalog) |
| Einstellungen | [Mehrere Firmen und Profile](docs/Einstellungen.md#firmen-und-profile) · [Datensicherung](docs/Einstellungen.md#datensicherung) · [Updates](docs/Einstellungen.md#updates) |
| Hilfe | [Drucker wird nicht gefunden](docs/Einstellungen.md#bluetooth) · [Papier einstellen und kalibrieren](docs/Einstellungen.md#papier-und-format) · [Schlüsselbund](docs/Einstellungen.md#schlüsselbund) |
| Entwicklung | [App bauen, testen und signieren](docs/Entwicklung.md) |

> [!NOTE]
> Label Helper ist ein unabhängiges Projekt und kein offizielles Produkt von MUNBYN, Etsy, DHL oder der Deutschen Post. Prüfe vor dem Versand Adresse, Porto, Barcode, Format und Druckbild.

<details>
<summary>Haftungsausschluss</summary>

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

</details>
