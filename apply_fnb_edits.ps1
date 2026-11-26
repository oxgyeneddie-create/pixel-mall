# apply_fnb_edits.ps1
#
# Adds the Food & Beverages hooks to four existing files WITHOUT replacing them,
# so anything you changed locally and have not pushed is kept.
#
# Run once, from the repo root (the folder that contains pubspec.yaml):
#     powershell -ExecutionPolicy Bypass -File .\apply_fnb_edits.ps1
#
# Every edit is checked first. If any anchor line is missing or appears a
# different number of times than expected, the script stops and writes nothing.

$ErrorActionPreference = 'Stop'

$edits = @(
  @{ File = 'lib/models/store_model.dart'; Count = 1;
     Find = 'final String  categoryName;';
     Replace = ([string]::Join("`n", @('final String  storeType;     // ''product'' | ''service''', '  final String  categoryName;'))) },
  @{ File = 'lib/models/store_model.dart'; Count = 1;
     Find = 'required this.categoryName,';
     Replace = ([string]::Join("`n", @('this.storeType = ''product'',', '    required this.categoryName,'))) },
  @{ File = 'lib/models/store_model.dart'; Count = 1;
     Find = 'bool get hasLocation => lat != null && lng != null;';
     Replace = ([string]::Join("`n", @('bool get hasLocation => lat != null && lng != null;', '  bool get isServiceCentre => storeType == ''service'';'))) },
  @{ File = 'lib/models/store_model.dart'; Count = 1;
     Find = 'categoryName:  categoryName,';
     Replace = ([string]::Join("`n", @('storeType:     map[''store_type'']   as String? ?? ''product'',', '      categoryName:  categoryName,'))) },
  @{ File = 'lib/models/store_model.dart'; Count = 1;
     Find = 'categoryName:  categoryName  ?? this.categoryName,';
     Replace = ([string]::Join("`n", @('storeType:     storeType,', '      categoryName:  categoryName  ?? this.categoryName,'))) },
  @{ File = 'lib/services/store_service.dart'; Count = 3;
     Find = 'category_id, city_code, store_number, store_slug, ';
     Replace = 'category_id, store_type, city_code, store_number, store_slug, ' },
  @{ File = 'lib/view/store_public_page.dart'; Count = 1;
     Find = 'import ''../utils/directions_launcher.dart'';';
     Replace = ([string]::Join("`n", @('import ''../utils/directions_launcher.dart'';', 'import ''../utils/service_kind.dart'';'))) },
  @{ File = 'lib/view/store_public_page.dart'; Count = 1;
     Find = 'import ''product_detail_screen.dart'';';
     Replace = ([string]::Join("`n", @('import ''product_detail_screen.dart'';', 'import ''service/fnb_centre_page.dart'';'))) },
  @{ File = 'lib/view/store_public_page.dart'; Count = 1;
     Find = 'data: (store) => _StoreBody(store: store, isDark: isDark),';
     Replace = ([string]::Join("`n", @('// Service centres get a page designed for their kind of service;', '        // everything else keeps the standard store page.', '        data: (store) => store.isServiceCentre &&', '                serviceKindFor(store.categoryName) == ServiceKind.fnb', '            ? FnbCentrePage(store: store)', '            : _StoreBody(store: store, isDark: isDark),'))) },
  @{ File = 'lib/view/profile_view.dart'; Count = 1;
     Find = 'import ''../services/store_service.dart'';';
     Replace = ([string]::Join("`n", @('import ''../services/store_service.dart'';', 'import ''../utils/service_kind.dart'';'))) },
  @{ File = 'lib/view/profile_view.dart'; Count = 1;
     Find = 'import ''profile/service_manager_screen.dart'';';
     Replace = ([string]::Join("`n", @('import ''profile/fnb_dashboard_screen.dart'';', 'import ''profile/service_manager_screen.dart'';'))) },
  @{ File = 'lib/view/profile_view.dart'; Count = 1;
     Find = 'onDashboardTap: () => _comingSoon(''Service centre dashboard''),';
     Replace = ([string]::Join("`n", @('onDashboardTap: () {', '                  final centre = _serviceCentre!;', '                  if (serviceKindFor(centre.categoryName) == ServiceKind.fnb) {', '                    _goThenReload(FnbDashboardScreen(store: centre));', '                  } else {', '                    _comingSoon(''Service centre dashboard'');', '                  }', '                },'))) }
)

$utf8 = New-Object System.Text.UTF8Encoding($false)
$texts = @{}

# 1. Read and verify everything before touching a file.
foreach ($e in $edits) {
  $path = Join-Path (Get-Location) $e.File
  if (-not (Test-Path $path)) { throw "Missing file: $($e.File). Run this from the repo root." }
  if (-not $texts.ContainsKey($e.File)) { $texts[$e.File] = [System.IO.File]::ReadAllText($path) }
  $found = [regex]::Matches($texts[$e.File], [regex]::Escape($e.Find)).Count
  if ($found -ne $e.Count) {
    throw "Anchor check failed in $($e.File): expected $($e.Count), found $found for:`n  $($e.Find)`nNothing was changed."
  }
}

# 2. Apply.
foreach ($e in $edits) { $texts[$e.File] = $texts[$e.File].Replace($e.Find, $e.Replace) }
foreach ($file in $texts.Keys) {
  [System.IO.File]::WriteAllText((Join-Path (Get-Location) $file), $texts[$file], $utf8)
  Write-Host "updated $file"
}
Write-Host 'Done. Now run: flutter pub get ; flutter analyze'
