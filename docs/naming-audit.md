# Stud0Gen naming audit — December 9, 2026

Active project documentation, mobile handoff instructions, validation/changelog
headings and test labels now use Stud0Gen. The Mac executable module/source folder
is Stud0GenApp; the shipped executable/product remains Stud0Gen. All 21 Swift tests
passed after the module rename. Existing website checks and shell syntax passed.

Build configuration now prefers STUD0GEN_RUNTIME_ROOT, STUD0GEN_APP_OUTPUT and
STUD0GEN_LEGACY_APP, with the installed Stud0Gen app as the default runtime source.
Previous environment names, the previous preference domain/library location and
an older installed-app fallback are retained solely for compatibility. Removing
those read paths could lose existing model locations/history or break builds.
They are not current product names and are not presented as branding.

Repository and hosting URLs retain their established infrastructure identifiers;
this cleanup does not move repositories, rename local checkouts, change live
hosting projects, rewrite Git history, replace installed apps or repackage old
release archives. Reach's public site, guides, AI prompts and release notes were
updated separately to refer to the Stud0Gen repository.
