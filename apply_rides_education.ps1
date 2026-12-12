# apply_rides_education.ps1
#
# Wires Rides and Education into the files you already have. Run it from the
# repo root AFTER unzipping pixel-mall-rides-education.zip over the project:
#     powershell -ExecutionPolicy Bypass -File .\apply_rides_education.ps1
#
# Safe to run twice (a file that already has its edit is skipped). Every
# anchor is checked before anything is written; if one is missing (your local
# file differs from the Dec 12 snapshot) nothing is changed and the message
# names the file and the text it could not find.

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Norm([string]$s) { return $s.Replace("`r`n", "`n") }

$plan = [ordered]@{}

$plan['lib/utils/provider_type.dart'] = @{
  Marker = @'
startsWith('educat')
'@
  Edits = @(
    @{
      Count = 1
      Find = @'
return name.startsWith('food') || name.startsWith('real estate');
'@
      Replace = @'
// Education is organization only in the app (schools). The database rule
  // in create_store_with_id was not extended, so it stays the looser side.
  return name.startsWith('food') ||
      name.startsWith('real estate') ||
      name.startsWith('educat');
'@
    }
  )
}

$plan['lib/view/profile/service_centre_setup_screen.dart'] = @{
  Marker = @'
_kindFields
'@
  Edits = @(
    @{
      Count = 1
      Find = @'
import '../../services/stay_service.dart';
'@
      Replace = @'
import '../../services/stay_service.dart';
import '../../utils/directory_kind.dart';
import '../../widgets/service/kind_fields.dart';
'@
    },
    @{
      Count = 1
      Find = @'
StayType? _stayType;
'@
      Replace = @'
StayType? _stayType;

  // Rides and Education: the extra fields on step 1 (see kind_fields.dart).
  final _kindFields = KindFieldsController();
  DirectoryKind? get _directoryKind =>
      directoryKindFor(widget.serviceCategoryName);
'@
    },
    @{
      Count = 1
      Find = @'
_whatsapp.dispose();
'@
      Replace = @'
_whatsapp.dispose();
    _kindFields.dispose();
'@
    },
    @{
      Count = 1
      Find = @'
final kind = serviceKindFor(store.categoryName);
'@
      Replace = @'
// Rides and Education keep their extra details in service_details, which a
    // plain create does not write. The centre exists by now, so a failure here
    // only asks the owner to add them from the centre page.
    final directory = _directoryKind;
    if (directory != null) {
      try {
        await _kindFields.saveFor(directory, store.id);
      } catch (e, st) {
        debugPrint('ServiceCentreSetup: details failed: $e\n$st');
        if (mounted) {
          _snack('Your centre is open, but its details were not saved. Add '
              'them from your centre page.');
        }
      }
    }
    if (!mounted) return;

    final kind = serviceKindFor(store.categoryName);
'@
    },
    @{
      Count = 1
      Find = @'
const _Label('Photos'),
'@
      Replace = @'
if (_directoryKind != null) ...[
            KindFields(
              kind: _directoryKind!,
              controller: _kindFields,
              enabled: !_submitting,
            ),
            const SizedBox(height: PMSpacing.lg),
          ],
          const _Label('Photos'),
'@
    }
  )
}

$plan['lib/view/service_centre_page.dart'] = @{
  Marker = @'
CentreDetailsCard(
'@
  Edits = @(
    @{
      Count = 1
      Find = @'
import '../utils/service_layout.dart';
'@
      Replace = @'
import '../utils/service_layout.dart';
import '../widgets/service/centre_details_card.dart';
'@
    },
    @{
      Count = 1
      Find = @'
            if (ownerFnb) ...[
'@
      Replace = @'
            // Rides and Education show their own details here; every other
            // kind returns an empty box.
            SliverToBoxAdapter(
              child: CentreDetailsCard(store: store, isOwn: isOwn),
            ),
            if (ownerFnb) ...[
'@
    }
  )
}

$plan['lib/view/talent_view.dart'] = @{
  Marker = @'
directoryKindFor
'@
  Edits = @(
    @{
      Count = 1
      Find = @'
import 'service_centres_screen.dart';
'@
      Replace = @'
import '../utils/directory_kind.dart';
import 'education/education_home_screen.dart';
import 'rides/rides_home_screen.dart';
import 'service_centres_screen.dart';
'@
    },
    @{
      Count = 1
      Find = @'
    switch (serviceKindFor(name)) {
'@
      Replace = @'
    // Rides and Education have their own home screens.
    switch (directoryKindFor(name)) {
      case DirectoryKind.rides:
        return const RidesHomeScreen();
      case DirectoryKind.education:
        return const EducationHomeScreen();
      case null:
        break;
    }
    switch (serviceKindFor(name)) {
'@
    }
  )
}

$plan['lib/widgets/market/services_section.dart'] = @{
  Marker = @'
directoryKindFor
'@
  Edits = @(
    @{
      Count = 1
      Find = @'
import '../../view/stays/stays_home_screen.dart';
'@
      Replace = @'
import '../../utils/directory_kind.dart';
import '../../view/education/education_home_screen.dart';
import '../../view/rides/rides_home_screen.dart';
import '../../view/stays/stays_home_screen.dart';
'@
    },
    @{
      Count = 1
      Find = @'
        builder: (_) => isStays
            ? const StaysHomeScreen()
            : ServiceCentresScreen(categoryId: id, categoryName: name),
'@
      Replace = @'
        builder: (_) => switch (directoryKindFor(name)) {
          DirectoryKind.rides => const RidesHomeScreen(),
          DirectoryKind.education => const EducationHomeScreen(),
          null => isStays
              ? const StaysHomeScreen()
              : ServiceCentresScreen(categoryId: id, categoryName: name),
        },
'@
    }
  )
}

$result = [ordered]@{}

foreach ($file in $plan.Keys) {
  $path = Join-Path (Get-Location) $file
  if (-not (Test-Path $path)) { throw "Missing file: $file. Run this from the repo root." }
  $raw  = [System.IO.File]::ReadAllText($path)
  $crlf = $raw.Contains("`r`n")
  $text = Norm $raw

  if ($text.Contains((Norm $plan[$file].Marker))) { Write-Host "already done: $file"; continue }

  foreach ($e in $plan[$file].Edits) {
    $find  = Norm $e.Find
    $found = [regex]::Matches($text, [regex]::Escape($find)).Count
    if ($found -ne $e.Count) {
      throw "Anchor check failed in ${file}: expected $($e.Count), found $found for:`n  $find`nNothing was changed."
    }
  }
  foreach ($e in $plan[$file].Edits) { $text = $text.Replace((Norm $e.Find), (Norm $e.Replace)) }
  if ($crlf) { $text = $text.Replace("`n", "`r`n") }
  $result[$file] = $text
}

foreach ($file in $result.Keys) {
  [System.IO.File]::WriteAllText((Join-Path (Get-Location) $file), $result[$file], $utf8)
  Write-Host "updated $file"
}
Write-Host 'Done. Now run: flutter analyze'
