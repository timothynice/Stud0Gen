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

## Repository and website rename — December 10, 2026

The existing GitHub repository was renamed in place to
<https://github.com/timothynice/Stud0Gen>, preserving its repository ID, history,
issues and GitHub redirects from `timothynice/h3-local`. The local origin now
uses the new URL. Never recreate the old repository name: doing so would replace
GitHub's redirects.

The existing Vercel project was renamed in place to `stud0gen` (project ID
`prj_DXanF5jQHMKiY8BXhnubEtTr9CGn`). The canonical website is
<https://stud0gen.vercel.app>. Keep the old `h3-local.vercel.app` and
`h3-local-timothynices-projects.vercel.app` aliases attached to production.
Host-specific permanent redirects in `website/vercel.json` send their pages,
assets and download paths to the canonical host, preserving query parameters.
Do not remove those aliases during future deployments.

Canonical/social metadata, source/support links, app credits link, trailer end
card and delivery instructions now use the new addresses. Existing downloadable
DMG and source archive bytes remain intact. The installed app, historical
immutable deployment URLs and local checkout path were not changed.

Validation: production deployment `dpl_CRwvBpx1iYBHG35DXs4wBVMZxooS` is Ready.
Both old website aliases return HTTP 308 for the homepage, privacy page with
query parameters and both download paths. The redirected DMG/source downloads
match their existing SHA-256 values. Canonical HTML, privacy, trailer and checksum
file match the local deployment files. Source/public parity and the site/media
checker pass. GitHub's old README/issues URLs return HTTP 301 to Stud0Gen,
and Git access through both repository names resolves to the same main commit.
