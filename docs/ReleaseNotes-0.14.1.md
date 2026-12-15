# Label Helper 0.14.1

## Etsy-Direktimport (experimentell)

- Unter **Einstellungen → Firmen** kannst du je Firma einen Etsy-Shop per OAuth verbinden. Die Anmeldung erfordert eine eigene registrierte Etsy-App und eine HTTPS-Rückleitung.
- **Versand → Etsy abrufen** ergänzt neue bezahlte, unversandte Bestellungen. Optional startet der Abruf beim Öffnen des Versandbereichs.
- Bei eingeschränkten Adressdaten bleiben Produktetiketten verfügbar. Adressen können über die Erweiterung oder CSV ergänzt werden.
- Die Verbindung hat Lesezugriff. Bestehende Aufträge werden weder gelöscht noch bei Etsy als versandt markiert.

[Anleitung zur Einrichtung](https://github.com/ni920/LabelHelper/tree/v0.14.1/docs/etsy)

## Produktetiketten und Druck

- Produktetiketten direkt im Versand prüfen und als Sammelauftrag drucken.
- Felder im Designer verschieben, Schriftgröße ändern und Layouts je Firma und Format speichern.
- Produktnamen und Typcodes mit eigenen Regeln übernehmen und die Papierzugabe anhand zweier Testdrucke einstellen.
- Die Initialisierung von drei SwiftUI-Ansichten ist jetzt mit dem Xcode-Build auf GitHub kompatibel.
