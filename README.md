# KartenWallet

Schlanke **Offline-First-App** für Kundenkarten, Einkaufsliste und Prospekte – ohne Konto, ohne Werbung und ohne Tracking.

- **Releases & APK-Downloads:** https://github.com/Steifbruda/KartenWallet/releases
- **Web-App (GitHub Pages):** https://steifbruda.github.io/KartenWallet/
- **Datenschutzerklärung:** https://steifbruda.github.io/KartenWallet/privacy.html
- **Feedback & Bugs:** https://github.com/Steifbruda/KartenWallet/issues

## Funktionen
- **Kundenkarten verwalten**: Barcodes speichern & im Vollbild an der Kasse anzeigen (mit Helligkeitsanpassung und Wachzustand).
- **Live- & Bild-Scanner**: Barcodes und Texte direkt auf dem Gerät erkennen (Google ML Kit, lokal).
- **Kartenfotos**: Optionale Fotos für Vorder- und Rückseite lokal speichern.
- **Ordnung & Schnellzugriff**: Favoriten, Kategorien, Suche, Listen- & Kachelansicht sowie Sortierung nach *Smart*, *Oft* oder *Manuell*.
- **Einkaufsliste**: Artikel hinzufügen, abhaken (erledigte rutschen automatisch nach unten), Markt zuordnen und direkt zum passenden Prospekt springen.
- **Prospekte**: Schnellzugriff auf Markt-Prospekte sowie eigene Links (`inAppBrowserView` mit Fallback).
- **Datenschutz & Sicherheit**: Optionale App-Sperre (Biometrie/Gerätesperre), `allowBackup="false"` unter Android, automatische Bereinigung verwaister Bilddateien.
- **Backup & Übertragung**: JSON- oder kompaktes Base64-Paket – inklusive eingebetteter lokaler Kartenbilder.

## APK auswählen
| Datei | Für welches Gerät? |
|---|---|
| `app-arm64-v8a-release.apk` | **Empfohlen** – moderne 64-Bit-Android-Smartphones |
| `app-armeabi-v7a-release.apk` | Ältere 32-Bit-Android-Smartphones |
| `app-x86_64-release.apk` | Emulatoren / x86-64-Geräte |

## Entwicklung
```bash
flutter pub get
flutter analyze
flutter test
```

Release-Builds:
```bash
flutter build apk --release --split-per-abi
flutter build appbundle --release
```
