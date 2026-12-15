# Etsy-Shop verbinden

Der experimentelle Direktimport nutzt die [Etsy Open API](https://developers.etsy.com/documentation/essentials/authentication/) mit OAuth und PKCE. Du benötigst eine eigene freigeschaltete Etsy-App. Die Browser-Erweiterung und CSV funktionieren weiterhin ohne API-Schlüssel.

## Einmal für die Etsy-App

1. Öffne [Deine Etsy-Apps](https://www.etsy.com/developers/your-apps) und wähle deine App aus oder registriere sie.
2. Registriere folgende Callback-URL bei Etsy genau wie angegeben, ohne Schrägstrich am Ende. Du kannst sie in Label Helper über **URL kopieren** übernehmen.

   `https://nico-saia.com/labelhelper/etsy/callback`

3. Speichere die Einstellung bei Etsy. Für alle Firmen mit demselben Keystring genügt ein Eintrag. Bereits verbundene Shops bleiben verbunden.

Die zentrale Seite erhält beim Aufruf kurzzeitig den OAuth-Code und die zufällige Sitzungskennung. Sie entfernt die Parameter aus der Adressleiste und öffnet Label Helper. Die App prüft die Sitzung und tauscht den Code mit PKCE direkt bei Etsy ein. Shared Secret und Tokens gehen nicht an die Rückleitungsseite. Der Webserver protokolliert diesen Pfad nicht im nginx-Zugriffsprotokoll. Vorgeschaltete Netzbetreiber können Verbindungsdaten verarbeiten.

Wer eine eigene Rückleitung betreibt, kann sie unter **Erweitert** eintragen. Dazu muss exakt diese eigene Adresse bei Etsy registriert sein. Eine [Beispielseite](callback.html) liegt im Repository.

## Für jede Firma

1. Wähle die Firma in der Seitenleiste. Öffne **Einstellungen → Firmen → Etsy Open API → API-Zugang einrichten**.
2. Trage Keystring und Shared Secret direkt in der App ein. Teile weder Schlüssel noch Rückleitungslinks.
3. Klicke **Bei Etsy anmelden**. Kontrolliere das angemeldete Verkäuferkonto im Browser und erlaube den Lesezugriff auf Bestellungen.
4. Öffne Label Helper über die Rückleitungsseite. Falls der Browser den Wechsel blockiert, wähle **Label Helper öffnen** oder **Link kopieren** und füge den Link in **Rückleitung mit Code** ein. Die Anmeldung gilt zehn Minuten. Bleibe bis zur Bestätigung in derselben Firma.
5. Kontrolliere den von Etsy gelieferten Shop und den Firmennamen. **Zuordnung bestätigen** speichert den Zugang im macOS-Schlüsselbund und startet den ersten Abruf. Bei falschem Shop brich ab, wechsle im Browser das Etsy-Konto und starte die Anmeldung erneut.
6. Aktiviere bei Bedarf **Beim Öffnen von Versand neue Bestellungen abrufen**. Für eine zweite Firma wiederhole die Schritte mit dem zweiten Etsy-Konto.

## Was wird übernommen?

**Versand → Etsy abrufen** ergänzt neue, bezahlte und unversandte Bestellungen mit physischen Artikeln. Die App übernimmt Stückzahlen und verfügbare Varianten. Bereits vorhandene Aufträge bleiben lokal erhalten, auch wenn sie bei Etsy später storniert oder versendet werden. Vor dem Druck den Status prüfen. Der Abruf unterstützt bis zu 1.000 offene Bestellungen.

Etsy kann den Zugriff auf Adressen regional einschränken. Dann kannst du Produktetiketten bereits vorbereiten. Ergänze die Adresse manuell oder übernimm dieselbe Bestellung über Erweiterung oder CSV in den Sammeldruck. Prüfe die Adresse und wähle die Bestellung anschließend zum Versand aus.

Die Berechtigung `transactions_r` erlaubt das Lesen. Label Helper sendet keine Trackingdaten und setzt keinen Versandstatus. Ein Abruf startet keinen Druck und kauft kein Porto. Der Profilexport enthält keine API-Zugangsdaten. **Verbindung trennen** löscht den lokalen Zugang. Die Etsy-Freigabe lässt sich zusätzlich im Etsy-Konto widerrufen.
