# design/strings: the app's strings, vendored

Every user-facing string of the companion app is authored in the shared string catalogue
(`dravr-ai/dravr-contremaitre`, `strings/<locale>.json`, five locales). This directory holds a
copy of the keys the app ships, and `Tools/StringsGenerator` turns that copy into Swift. Nothing
here is edited by hand, and no sentence is written in Swift.

| File | What it is |
|---|---|
| `strings.include` | The keys the app ships: a namespace (`companion.`) or one dotted key per line |
| `<locale>.json` | The included keys of one locale, nested as the catalogue nests them |
| `strings.lock.json` | The catalogue commit the copies were taken from, and the SHA-256 of every file above |

The catalogue is private and this repository is public, so only the keys in `strings.include`
are copied: the app's own `companion` namespace and the shared words its screens show unchanged.

## What is generated

`strings-generator generate` writes, into `Packages/DravrStrings`:

- `Sources/DravrStrings/Resources/Localizable.xcstrings`: one entry per key, in `en`, `fr`, `es`,
  `de` and `pt`, with English as the source language like every catalog in this repository.
- `Sources/DravrStrings/Generated/L10n*.swift`: a caseless enum tree with one typed accessor per
  key. `companion.rooms.unread_one` and `_other` become `L10n.Companion.Rooms.unread(count:)`.
- `Tests/DravrStringsTests/Generated/L10nSamples.swift`: one call per accessor, which the package's
  tests resolve in every locale.

How a catalogue value maps:

| Catalogue | String Catalog |
|---|---|
| `{{name}}` | `%N$@`, a `String` argument. `N` is the slot's position in the English value, in every locale, so a translation may reorder its slots |
| `{{count}}`, `{{limit, number}}` | `%N$lld`, an `Int` argument |
| `{0}`, `{1}` (server-rendered keys) | `%1$@`, `%2$@`, by number |
| `stem_one` / `stem_other`, or `stemOne` / `stemN` | one entry `stem` with plural variations |
| a literal `%` | `%%` when the entry takes arguments, unchanged otherwise |

Plural forms follow CLDR per locale: `one` and `other` everywhere, `many` only in French, Spanish
and Portuguese when the catalogue writes it. French and Portuguese also get an explicit `zero`
form equal to the singular: the catalogue writes "0 non lu", and European Portuguese would
otherwise read zero with the plural form.

The generator stops, naming the locale and the key, on anything it cannot map exactly: a locale
missing a key, a slot dropped or renamed by a translation, a value mixing both slot styles, a
number formatter with options, an inline markup tag, an ordinal plural, a plural family with no
`other` form or no `count`.

## Changing a string

1. Change it in dravr-contremaitre, all five locales, and land it there.
2. Vendor from a checkout of that commit, then generate:

   ```bash
   swift run --package-path Tools/StringsGenerator --scratch-path .derived/spm/StringsGenerator \
       strings-generator vendor --source ../dravr-contremaitre --design design/strings
   swift run --package-path Tools/StringsGenerator --scratch-path .derived/spm/StringsGenerator \
       strings-generator generate --design design/strings --package Packages/DravrStrings
   ```

   `vendor` reads the checkout's `HEAD` itself and refuses a checkout whose `strings/` has
   uncommitted changes, so the lockfile always names a real commit.
3. Commit `design/strings` and `Packages/DravrStrings` together.

To ship one more key, add it to `strings.include` first, then vendor and generate.

## The drift check

`scripts/ci/check-generated-strings.sh` regenerates into a temporary directory and fails when the
result differs from what is committed, when a vendored file no longer matches the lockfile, or
when the run produced nothing. The generator's own tests run in the gate's tier 5, before it.
