# apply_fnb_v2.ps1
#
# Moves the Food & Beverages menu into your ServiceCentrePage (so it follows
# service_layout.dart) and removes the separate F&B page from the first drop.
#
# Run from the repo root (the folder that contains pubspec.yaml), AFTER
# unzipping pixel-mall-fnb-v2.zip:
#     powershell -ExecutionPolicy Bypass -File .\apply_fnb_v2.ps1
#
# Safe to run twice: a file that already has its edit is skipped. Every anchor
# is checked before any file is written; if one is missing the script stops
# and changes nothing.

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)

$plan = @{}

$plan['lib/utils/service_layout.dart'] = @{ Marker = 'return _fnb;'; Edits = @(
  @{ Count = 1; Find = 'enum ServiceSection { about, hours, location, reviews }'; Replace = 'enum ServiceSection { menu, about, hours, location, reviews }' },
  @{ Count = 1; Find = 'static const _education = ServiceLayoutSpec('; Replace = ([string]::Join("`n", @('static const _fnb = ServiceLayoutSpec(', '    layout: ServiceLayout.hospitality,', '    coverHeight: 260,', '    actionLabel: ''Order'',', '    sections: [', '      ServiceSection.menu,', '      ServiceSection.hours,', '      ServiceSection.about,', '      ServiceSection.location,', '      ServiceSection.reviews,', '    ],', '  );', '', '  static const _education = ServiceLayoutSpec('))) },
  @{ Count = 1; Find = 'if (has([''food'', ''beverage'', ''restaurant'', ''real estate'', ''accommodation'','; Replace = ([string]::Join("`n", @('if (has([''food'', ''beverage'', ''restaurant''])) return _fnb;', '    if (has([''real estate'', ''accommodation'','))) }
) }
$plan['lib/view/service_centre_page.dart'] = @{ Marker = 'FnbMenuSection('; Edits = @(
  @{ Count = 1; Find = 'import ''../widgets/store/glass.dart'';'; Replace = ([string]::Join("`n", @('import ''../widgets/store/fnb_menu_section.dart'';', 'import ''../widgets/store/glass.dart'';'))) },
  @{ Count = 1; Find = 'case ServiceSection.about:'; Replace = ([string]::Join("`n", @('case ServiceSection.menu:', '        return FnbMenuSection(storeId: store.id, isDark: isDark);', '      case ServiceSection.about:'))) }
) }
$plan['lib/view/store_public_page.dart'] = @{ Marker = 'ServiceCentrePage('; Edits = @(
  @{ Count = 1; Find = ([string]::Join("`n", @('import ''../utils/service_kind.dart'';', ''))); Replace = '' },
  @{ Count = 1; Find = 'import ''service/fnb_centre_page.dart'';'; Replace = 'import ''service_centre_page.dart'';' },
  @{ Count = 1; Find = 'store.isServiceCentre &&'; Replace = 'store.isServiceCentre' },
  @{ Count = 1; Find = ([string]::Join("`n", @('serviceKindFor(store.categoryName) == ServiceKind.fnb', ''))); Replace = '' },
  @{ Count = 1; Find = '? FnbCentrePage(store: store)'; Replace = ([string]::Join("`n", @('? ServiceCentrePage(', '                store: store,', '                isDark: isDark,', '                followRow: ({required bool showFollow}) => _FollowRow(', '                  store: store,', '                  isDark: isDark,', '                  showFollow: showFollow,', '                ),', '              )'))) }
) }

$result = @{}

# 1. Read and verify everything first.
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

# 2. Write.
foreach ($file in $result.Keys) {
  [System.IO.File]::WriteAllText((Join-Path (Get-Location) $file), $result[$file], $utf8)
  Write-Host "updated $file"
}

# 3. Remove the files from the first drop that are no longer used.
if (Test-Path 'lib/view/service/fnb_centre_page.dart') { Remove-Item 'lib/view/service/fnb_centre_page.dart'; Write-Host 'removed lib/view/service/fnb_centre_page.dart' }
if (Test-Path 'lib/utils/whatsapp_launcher.dart') { Remove-Item 'lib/utils/whatsapp_launcher.dart'; Write-Host 'removed lib/utils/whatsapp_launcher.dart' }
if ((Test-Path 'lib/view/service') -and -not (Get-ChildItem 'lib/view/service')) { Remove-Item 'lib/view/service' }

Write-Host 'Done. Now run: flutter analyze'
