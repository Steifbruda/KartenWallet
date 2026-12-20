$ErrorActionPreference = 'Stop'

# 1. Kaputte Generics suchen (z. B. List>, >[], whereType>, Map>)
$patterns = @(
  '(?<!\w)List\s*>\s*[\(\[,;]',
  '(?<!\w)Map\s*>\s*[\(\[,;]',
  '(?<!\w)whereType\s*>\s*\(',
  '(?<![A-Za-z0-9_>])\s*>\s*\[\]'
)
$hits = Get-ChildItem -Path lib -Filter *.dart -Recurse |
  Select-String -Pattern $patterns

if ($hits) {
  $hits | Format-Table Path, LineNumber, Line -AutoSize
  throw "Kaputte Generics in lib/ gefunden."
}

# 2. Keine material_ui-Imports in data/ und models/
$leaks = Get-ChildItem -Path lib\data, lib\models -Filter *.dart -Recurse -ErrorAction SilentlyContinue |
  Select-String -Pattern 'package:material_ui/material_ui\.dart'

if ($leaks) {
  $leaks | Format-Table Path, LineNumber, Line -AutoSize
  throw "Unerlaubter material_ui-Import in data/ oder models/."
}

# 3. Formatierung & Analyzer
dart format --output=none --set-exit-if-changed lib
flutter analyze