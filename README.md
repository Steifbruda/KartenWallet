# KartenWallet

Schlanke **Offline-First-App** für Kundenkarten, Gutscheine, Kassenbons, Einkaufsliste und Prospekte – ohne Konto, ohne Werbung und ohne Tracking.

- **Releases & APK-Downloads:** https://github.com/Steifbruda/KartenWallet/releases
- **Web-App (GitHub Pages):** https://steifbruda.github.io/KartenWallet/
- **Datenschutzerklärung:** https://steifbruda.github.io/KartenWallet/privacy.html
- **Feedback & Bugs:** https://github.com/Steifbruda/KartenWallet/issues

## Funktionen
- **Kundenkarten verwalten**: Barcodes (EAN-13, EAN-8, UPC-A, Code 128, QR, Aztec, DataMatrix, PDF417) speichern & im Vollbild an der Kasse anzeigen (mit Helligkeitsanpassung und Wachzustand).
- **Live- & Bild-Scanner**: Barcodes, geteilte KartenWallet-QR-Codes und Texte direkt auf dem Gerät erkennen (Google ML Kit, lokal).
- **Kartenfotos & Kassenbon-Archiv**: Optionale Fotos für Vorder- und Rückseite sowie Kassenbons inkl. Betrag lokal speichern.
- **Gutscheine, Guthaben & Ablauf-Erinnerungen**: Guthaben-Übersicht inkl. Teilbetrag-Rechner (Abziehen/Aufladen) sowie lokale Ablauf-Benachrichtigungen (14, 3, 1 Tag vorher und am Ablauftag).
- **Ordnung & Schnellzugriff**: Favoriten, Kategorien, Filter (Gutscheine, Läuft bald ab, Abgelaufen), Suche, Listen- & Kachelansicht sowie Sortierung nach *Smart*, *Oft* oder *Manuell*.
- **Einkaufsliste**: Artikel hinzufügen, abhaken (erledigte rutschen automatisch nach unten), Markt zuordnen und direkt zur passenden Karte oder zum Prospekt springen.
- **Prospekte & optionaler Online-Angebots-Feed**: Schnellzugriff auf Markt-Prospekte, eigene Links sowie optional abrufbare Angebots-Links (`offers.json` mit Offline-Cache, in den Einstellungen abschaltbar).
- **Datenschutz & Sicherheit**: Optionale globale App-Sperre (Biometrie/Gerätesperre inkl. Android `FLAG_SECURE`), deaktiviertes Android-Cloud-/D2D-Backup (`allowBackup="false"`, `dataExtractionRules`), automatische Bereinigung verwaister Bilddateien.
- **Backup & Übertragung**: JSON- oder kompaktes Base64-Paket inklusive eingebetteter lokaler Karten- und Kassenbon-Bilder – optional mit Passwort per **AES-256-GCM + PBKDF2** verschlüsselt.

## APK auswählen
| Datei | Für welches Gerät? |
|---|---|
| `app-arm64-v8a-release.apk` | **Empfohlen** – moderne 64-Bit-Android-Smartphones |
| `app-armeabi-v7a-release.apk` | Ältere 32-Bit-Android-Smartphones |
| `app-x86_64-release.apk` | Emulatoren / x86-64-Geräte |

## Entwicklung
```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Release-Builds:
```bash
flutter build apk --release --split-per-abi
flutter build appbundle --release
```
