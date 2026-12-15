[← Label Helper](../README.md) · [Versand](Versand.md) · [Einstellungen](Einstellungen.md)

# Produktetiketten

## Artikel zuordnen

1. Lade eine Bestellung über die [Etsy-API](etsy/README.md), die [Browser-Erweiterung](../BrowserExtension/README.md) oder eine Etsy-CSV mit Artikeln, Mengen und Varianten.
2. Wähle die Bestellung in **Versand** und öffne **Produktetiketten** neben der Bestellnummer. Klicke auf einen Artikel, um sein Etikett zu sehen.
3. Bei **„bitte zuordnen“** öffne **Produktetiketten bearbeiten**. Prüfe Produktname, Variante, Typcode und Menge. Die App zeigt zuerst die nächste unklare Position.
4. Prüfe die **Druckliste**. Sobald alle Angaben vollständig sind, kannst du die Produktetiketten der Bestellung zusammen drucken.

| Aktion | Wirkung |
| --- | --- |
| **Übernehmen** | Gilt für diese Bestellung. |
| **Übernehmen & merken** | Speichert Name, Variante und Typcode für denselben Artikeltitel mit denselben Optionen. Die Menge kommt bei jeder Bestellung aus den aktuellen Bestelldaten. |
| **Vergessen** | Entfernt die gespeicherte Zuordnung. |

Fehlen Artikel, öffne die Bestelldetails in Etsy und übernimm die Bestellung erneut. Eine reine Adressdatei enthält keine Produktdaten. Unklare Mengen musst du bestätigen.

## Hersteller und Layout

Als Hersteller dient der **Absender** der aktiven Firma. Eine abweichende Angabe hat Vorrang. Mit **Absender verwenden** stellst du den Standard wieder her. Format, Hersteller und optionale Kontaktdaten bleiben je Firma gespeichert.

Unter **Designer → Produktetikett** kannst du Felder verschieben und die Schriftgröße ändern. Bei automatischer Höhe folgt ein Feld dem Text darüber. Vertikales Verschieben setzt seine Höhe fest. Die App speichert die Positionen pro Firma und Papiergröße und übernimmt sie in den [Profilexport](Einstellungen.md#firmen-und-profile).

## Produktname und Typcode

Im **Designer → Produktetikett** kannst du einen Teil des Artikeltitels per regulärem Ausdruck auswählen und daraus einen Typcode vorschlagen lassen.

Für den Titel **Keramik Tasse** und die Variante **Blau** ergibt sich folgendes Beispiel.

| Feld | Eingabe | Ergebnis |
| --- | --- | --- |
| Regulärer Ausdruck | `Keramik (\w+)` | Tasse |
| Typcode-Vorlage | `ART-{NAME:3}-{VARIANTE:2}` | `ART-TAS-BL` |

Prüfe, ob die Codes eindeutig sind. Gemerkte Zuordnungen und der Katalog haben Vorrang. Ohne aktiven Katalog kannst du **Regex-Treffer automatisch für den Druck übernehmen** einschalten, wenn beide Felder ausgefüllt sind. Erhalten verschiedene Produkte derselben Bestellung denselben generierten Code, verlangt die App eine Prüfung. Den Druck startest du selbst.

## Produktkatalog

Für freie Eingaben brauchst du keine Datei. Für einen eigenen Katalog öffne **Einstellungen → Produktkatalog → Profilordner öffnen**. Speichere dort eine `Produktprofil.json`, aktiviere **Lokales Produktprofil verwenden** und wähle **Neu laden**.

```json
{
  "name": "Keramik",
  "prefix": "ART",
  "products": [{ "name": "Tasse", "code": "TAS" }],
  "variants": [{ "name": "Rot", "code": "R", "aliases": ["Rubin"] }],
  "exclusions": ["Set"]
}
```

„Tasse Rubin“ ergibt `ART-TAS-R`. Mehrdeutige Treffer erfordern eine Bestätigung. Verwende für unterschiedliche Shops eindeutige Profilnamen, da die App gemerkte Zuordnungen daran bindet.

## Sammeldruck

- Pro Etsy-Bestellnummer kannst du bis zu **100 Etiketten** drucken. Die App prüft alle Positionen vorab auf fehlende Angaben, Überlappungen und Platzmangel.
- Bei Endlosrollen ohne passende Bluetooth-Unterstützung öffnet sich der macOS-Druckdialog für USB. Wähle **alle Seiten und eine Kopie**. Jede bestellte Einheit hat bereits eine eigene Seite.
- Bei Fehlern stoppt der Druck. Die App protokolliert bestätigte Ausgaben. Einen erneuten Druck musst du freigeben. Porto und Versandetiketten druckst du separat.
