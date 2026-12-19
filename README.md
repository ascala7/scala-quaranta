# Scala Quaranta

Scala Quaranta (Scala 40), the Italian rummy game, as a native iPhone app (SwiftUI): you against one to three
computer opponents at Easy, Medium or Hard.

- [Game rules](GAME_RULES.md)
- [Requirements](REQUIREMENTS.md)
- [How the computer players work, and how they were tested](docs/AI.md)

## Layout

- `Engine/`: Swift package with all game rules and AI. Pure Swift, no UI; tested with `swift test`.
- `App/`: the SwiftUI app, a thin layer over the engine. The Xcode project is generated with XcodeGen.

## Run it

```bash
brew install xcodegen          # once
cd App && xcodegen generate && open ScalaQuaranta.xcodeproj
```

Pick the **ScalaQuaranta** scheme and an iPhone simulator (or your phone), then press ⌘R.

## Test it

```bash
cd Engine && swift test        # rules, solver and AI
```

UI tests: ⌘U in Xcode.

## Credits

Card designs by Adrian Kennard, [www.me.uk/cards](https://www.me.uk/cards/), released into the
public domain under CC0. Court cards are based on 19th-century Goodall & Son designs.
