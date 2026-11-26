# apply_setup_flow.ps1
#
# Points "Open a service centre" at the new three-step setup screen and passes
# the centre's name to the menu screen. Run from the repo root AFTER unzipping
# pixel-mall-fnb-v3.zip:
#     powershell -ExecutionPolicy Bypass -File .\apply_setup_flow.ps1
#
# Safe to run twice (a file that already has its edit is skipped). Every anchor
# is checked first; if one is missing nothing is changed.

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)

$plan = @{}

$plan['lib/view/profile/service_category_picker_screen.dart'] = @{ Marker = 'ServiceCentreSetupScreen('; Edits = @(
  @{ Count = 1; Find = 'import ''create_store_screen.dart'';'; Replace = 'import ''service_centre_setup_screen.dart'';' },
  @{ Count = 1; Find = 'builder: (_) => CreateStoreScreen('; Replace = 'builder: (_) => ServiceCentreSetupScreen(' }
) }
$plan['lib/view/service_centre_page.dart'] = @{ Marker = ([string]::Join("`n", @('FnbMenuSection(', ''))); Edits = @(
  @{ Count = 1; Find = 'FnbMenuSection(storeId: store.id, isDark: isDark);'; Replace = ([string]::Join("`n", @('FnbMenuSection(', '          storeId: store.id,', '          storeName: store.name,', '          isDark: isDark,', '        );'))) }
) }

$result = @{}

foreach ($file in $plan.Keys) {
  $path = Join-Path (Get-Location) $file
  if (-not (Test-Path $path)) { throw "Missing file: $file. Run this from the repo root." }
  $raw  = [System.IO.File]::ReadAllText($path)
  $crlf = $raw.Contains("`r`n")
  $text = $raw.Replace("`r`n", "`n")

  if ($text.Contains($plan[$file].Marker)) { Write-Host "already done: $file"; continue }

  foreach ($e in $plan[$file].Edits) {
    $found = [regex]::Matches($text, [regex]::Escape($e.Find)).Count
    if ($found -ne $e.Count) {
      throw "Anchor check failed in ${file}: expected $($e.Count), found $found for:`n  $($e.Find)`nNothing was changed."
    }
  }
  foreach ($e in $plan[$file].Edits) { $text = $text.Replace($e.Find, $e.Replace) }
  if ($crlf) { $text = $text.Replace("`n", "`r`n") }
  $result[$file] = $text
}

foreach ($file in $result.Keys) {
  [System.IO.File]::WriteAllText((Join-Path (Get-Location) $file), $result[$file], $utf8)
  Write-Host "updated $file"
}
Write-Host 'Done. Now run: flutter analyze'

