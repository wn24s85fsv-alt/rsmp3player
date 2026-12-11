# MP3 Player

Minimaler Offline-Player für iOS 17+. Keine Accounts, kein Tracking, keine Abhängigkeiten.

## Funktionen
- MP3/M4A/AAC/WAV/FLAC abspielen
- Import über „+“ (Dateien-App) oder direkt in den App-Ordner legen
  (Dateien › Auf meinem iPhone › MP3 Player, oder per Finder am Mac)
- Wiedergabe im Hintergrund, Steuerung über Sperrbildschirm/Kontrollzentrum/AirPods
- Zufall, Wiederholen, Vor-/Zurückspulen, Wischen zum Löschen

## Bauen

### Variante A: XcodeGen (am schnellsten)
```
brew install xcodegen
cd MP3Player
# In project.yml: PRODUCT_BUNDLE_IDENTIFIER und DEVELOPMENT_TEAM eintragen
xcodegen
open MP3Player.xcodeproj
```

### Variante B: von Hand in Xcode
1. Xcode › New Project › iOS App (SwiftUI, Swift), Name „MP3Player“
2. Die generierte `ContentView.swift` und `<Name>App.swift` löschen,
   die drei .swift-Dateien aus `MP3Player/` hineinziehen
3. Target › Signing & Capabilities › „+ Capability“ › Background Modes › „Audio, AirPlay, and Picture in Picture“ anhaken
4. Target › Info › zwei Keys hinzufügen (beide auf YES):
   - `Application supports iTunes file sharing` (UIFileSharingEnabled)
   - `Supports opening documents in place` (LSSupportsOpeningDocumentsInPlace)
5. Minimum Deployment auf iOS 17.0 setzen

## Aufs iPhone
- Direkt: iPhone per Kabel anschließen, als Ziel wählen, ▶︎ (Entwicklermodus am iPhone aktivieren)
- Als IPA: Product › Archive › Distribute App › „Release Testing“ (Ad Hoc) oder „Debugging“
  → die IPA lässt sich auf registrierten Geräten installieren
- Oder über TestFlight, dann hält die Installation 90 Tage und braucht kein Kabel
