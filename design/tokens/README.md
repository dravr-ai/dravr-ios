# Vendored design tokens

`boreal-tokens.json` is the Boreal design system as data. It is exported by dravr-platform
(`packages/shared-constants/scripts/generate-native-tokens.ts`, from `design-system.ts`) and copied
here unchanged. `tokens.lock.json` records the repository, the commit and the path it was taken
from, and the SHA-256 of the bytes.

Neither file is edited by hand. The token generator refuses a lockfile that names another
repository or path, a revision that is not a full lowercase 40-character commit hash or a digest
that is not a SHA-256, and a `boreal-tokens.json` whose digest is not the one in the lockfile.
`scripts/ci/check-generated-tokens.sh` fails while `Packages/DravrDesign` is not exactly what the
generator writes from these two files; `scripts/ci/check-generated-tokens.sh --self-test` plants
each of those defects in a scratch copy and fails unless the check fires on every one.

## Taking a newer export

```bash
REV=<full 40-character dravr-platform commit>
curl -fsSL -o /tmp/boreal-tokens.json \
    "https://raw.githubusercontent.com/dravr-ai/dravr-platform/$REV/packages/shared-constants/boreal-tokens.json"

TOOL="swift run --package-path Tools/TokenGenerator --scratch-path .derived/spm/TokenGenerator token-generator"
$TOOL pin --from /tmp/boreal-tokens.json --revision "$REV" --tokens design/tokens
$TOOL generate --tokens design/tokens --output Packages/DravrDesign/Sources/DravrDesign
scripts/ci/check-generated-tokens.sh
```

Commit the two files here together with the regenerated `Resources/Boreal.xcassets` and
`Generated/BorealTokens.swift`. A token that was removed upstream removes its Swift accessor, so
the build names every place that still draws with it.

## What the generator reads

The scheme-paired colours under `colors` (the MD3 tree, brand, pillars, feedback hues, bound inks,
hairlines with their alpha), `spacing`, `radius`, and `typography.fontWeight` and
`typography.brandTrackingEm`. A colour group it has no section for stops generation, so a new group
upstream is a decision here, never a silent omission. An alpha is written to the asset catalog
with three decimals, so an alpha that needs more is refused too: nothing is rounded on the way out. The other sections of the file (the tonal
palette, provider inks, gradients, shadows, font families) are not turned into Swift.
