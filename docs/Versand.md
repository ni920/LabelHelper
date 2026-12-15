[← Label Helper](../README.md) · [Produktetiketten](Produktetiketten.md) · [Einstellungen](Einstellungen.md)

# Versand

Unter **Versand** kannst du eine Bestellung auswählen, einen Brief anlegen, ein Paketlabel öffnen oder einen Entwurf fortsetzen. Prüfe bei mehreren Firmen oben links, welches Profil aktiv ist.

## Brief und Paket unterscheiden

Wähle die **Versandart** pro Bestellung. Liefert Etsy über die API eine eindeutige Versandmethode, schlägt Label Helper bei neuen Bestellungen Brief oder Paket vor. Fehlt die Angabe oder widersprechen sich die Daten, wählst du selbst. **Etsy abrufen** ergänzt fehlende Informationen und behält deine manuelle Auswahl bei.

| Ausgangspunkt | Nächster Schritt |
| --- | --- |
| Einzelner Brief | **Neuer Brief** wählen und Empfänger, Frankierung und Vorschau prüfen. |
| Mehrere Briefe | Bestellungen markieren und im [Sammeldruck](#sammeldruck) prüfen. |
| Paket mit gekauftem Label | **DHL-PDF …** öffnen. Prüfe Empfänger, Sendungsnummer und den Ausschnitt von 100 × 150 mm. Lässt sich das Label nicht erkennen, öffne eine andere PDF-Datei. |
| Paket ohne Label | **DHL-Paket vorbereiten** öffnet [DHL Private Shipping](#dhl-private-shipping). |
| Andere Datei | Über **Importieren → PDF oder Bild öffnen …** eine PDF-, PNG- oder JPEG-Datei proportional ins gewählte Format einpassen. |

Kontrolliere vor dem Bluetooth-Druck die Schwarz-Weiß-Vorschau mit 203 dpi. Die App überträgt die Druckdaten direkt an den RW403B. Bei einer fehlenden Verbindung kannst du den Drucker in der Vorschau verbinden. Vorbereitete Aufträge behalten ihr Format, auch wenn du die Voreinstellung später änderst.

## Sammeldruck

1. **Bestellungen laden.** Nutze den [Etsy-Direktimport](etsy/README.md), die [Browser-Erweiterung](../BrowserExtension/README.md) oder **Etsy-CSV …**. Bei einer CSV wählst du mehrere Zeilen per ⌘-Klick oder **Alle auswählen** aus.
2. **Briefe auswählen.** Markiere im Versand die gewünschten Briefe. Falls die Suche ausgewählte Bestellungen ausblendet, lösche den Suchbegriff vor dem Druck.
3. **Angaben prüfen.** Klicke rechts auf die Adresszeile, um die Anschrift zu korrigieren. Auf der Endlosrolle steht der Packhinweis unter der Schnittlinie. Du kannst ihn ergänzen, ändern oder leeren.
4. **Frankieren und drucken.** Wähle bei frankierten Briefen das Porto je Brief. Die App reserviert für jede Bestellung eine eigene Marke der gewählten Portostufe.

**Nach diesem Brief anhalten** schließt den laufenden Brief ab. Offene Bestellungen bleiben erhalten. Prüfe bereits gestartete Briefe im [Label-Verlauf](#label-verlauf). Gedruckte Bestellungen mit bekannter Bestellnummer sind im Sammeldruck gesperrt.

## Briefmarken

Über **Importieren → Briefmarken-PDF öffnen …** lädst du auch mehrseitige Internetmarken-PDFs der Deutschen Post. Label Helper verteilt die Marken in Originalgröße auf die Etiketten. Beim erneuten Import bleibt der lokale Druckstatus erhalten.

Bei getrenntem Druck kommt zuerst die Adresse und dann die reservierte Marke. Im **Designer → Brief & Porto** kannst du beides auf einem Etikett platzieren und die Positionen in der Vorschau anpassen. Unter **Einstellungen → Briefmarken** findest du das Layout für Bündel und das automatische Kopieren der Sendungsnummer.

> [!WARNING]
> Verwende jede Briefmarke nur für eine Sendung. Prüfe unterbrochene Drucke und vernichte einen unbrauchbaren Ausdruck vor dem Nachdruck.

## DHL Private Shipping

Die Anbindung ist **experimentell** und wurde mit Beispieldaten getestet. Für ein bereits gekauftes DHL-PDF reicht der Import in **Versand**.

1. **Zugang einrichten.** Wähle die richtige Firma und öffne **Einstellungen → DHL**. Du brauchst einen [API-Schlüssel für DHL Private Shipping](https://developer.dhl.com/api-reference/dhl-parcel-de-private-shipping-post-parcel-germany). Das Passwort deines DHL-Kundenkontos gehört nicht in dieses Feld. Die App speichert die Schlüssel pro Firma und Umgebung getrennt im macOS-Schlüsselbund.
2. **Sandbox testen.** Wähle **DHL-Paket → Produkte laden** und bereite einen Testwarenkorb mit Beispieldaten vor. Für die Test-Bezahlseite gelten die Zugangsbedingungen von DHL. Testetiketten sind für den Versand ungültig.
3. **Echtbetrieb vorbereiten.** Dafür brauchst du eine Freischaltung von DHL. Wähle im Versand eine Paketbestellung aus. Prüfe beide Anschriften und die E-Mail-Adresse. Unterstützt werden einfache deutsche Inlandsprodukte ohne Zusatzleistungen und deutsche Hausanschriften ohne Zusatzzeile.
4. **Bei DHL bezahlen.** Nach deiner Bestätigung übermittelt die App die Daten an DHL und nimmt die Bestellung aus der Briefauswahl. Kontrolliere Konto, Maße, Gewicht und Preis im Browser und schließe die Zahlung dort ab.
5. **Label drucken.** Öffne in **DHL-Paket** die bezahlte PDF-Datei oder rufe sie im Echtbetrieb mit einer vorhandenen PAKID ab. Vergleiche die Empfängeradresse vor dem Druck.

> [!IMPORTANT]
> Die App erhält keine automatische Zahlungsbestätigung. Ein angefragter Warenkorb belegt keinen Kauf. Prüfe vor einem erneuten Versuch bei DHL, ob du das Label bereits bezahlt hast.

## Label-Verlauf

Nach dem Druck kannst du die Sendungsnummer kopieren oder **Neuer Versand** wählen. Über **Druckaufträge** gelangst du zu vorbereiteten Aufträgen.

- **Briefe.** Der Verlauf enthält Empfänger, Etsy-Bestellnummer, Marke, Sendungsnummer und Druckfortschritt. Bei abgeschlossenen Briefen kannst du **Nur Adresse**, **Nur Briefmarke** oder **Adresse und Briefmarke** erneut öffnen.
- **Pakete.** Die App liest Empfänger, Adresse, Produkt, Sendungsnummer und Warenkorbnummer aus dem DHL-PDF, soweit erkennbar. Solange die Druckdateien vorhanden sind, kannst du den Auftrag erneut öffnen.
- **Export.** Mit **Verlauf als CSV exportieren …** speicherst du den Verlauf als CSV für Excel oder Numbers. Die Datei enthält Empfängerdaten.
