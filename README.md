# One More Goat · بعد صخلة

A small pixel-art puzzle about a round boat on the old Tigris, and everybody who wants to come along: hens, goats, wolves, a buffalo, a watermelon that will not sit still.

**[Download the APK for Android](https://github.com/ahmed-progra/one-more-goat/releases/latest)** · free, no ads, no account, works without internet · English and Iraqi Arabic

![The first minutes of the game, in English and Arabic](docs/one_more_goat.gif)

## How to play

- Three are waiting at every stop. Drag one of them to a seat and keep the boat level.
- The number says how many stops they stay. When they leave, their weight leaves with them.
- Give the same number to several and they get off together: far more coins.
- Goats eat cabbages. Wolves eat goats and hens. Watermelons roll.
- AWAY sends somebody off and costs a bead.
- Once you have seen Tikrit, a dust storm follows you. Groups push it back. One switch in the menu turns it off.
- Seven towns, 72 stops, from Mosul to Basra.

<p>
<img src="docs/store/en_2.png" width="200" alt="The dust storm has nearly reached the boat">
<img src="docs/store/en_4.png" width="200" alt="Five get off together in Baghdad">
<img src="docs/store/ar_3.png" width="200" alt="The goat is about to eat the cabbage, in Arabic">
<img src="docs/store/ar_5.png" width="200" alt="A full boat at night before Amara, in Arabic">
</p>

## Install

1. Open the [latest release](https://github.com/ahmed-progra/one-more-goat/releases/latest) on the phone and download `one-more-goat-0.3.1.apk`.
2. Open the file. Android asks once whether your browser may install apps: allow it.
3. Play Protect may want to scan a file that does not come from the Play Store. Let it.

This is an early version. If something is wrong, please [open an issue](https://github.com/ahmed-progra/one-more-goat/issues) with the model of the phone.

## بالعربي

إنت صاحب قفة على دجلة، والكل يريد يصعد. اسحب راكب لمكانه وخلي القفة متوازنة. الرقم على الراكب يعني كم محطة يبقى. إذا نزلوا سوا يدفعون أكثر.

**[نزّل اللعبة للأندرويد](https://github.com/ahmed-progra/one-more-goat/releases/latest)**: مجانية، بدون إعلانات، وتشتغل بدون إنترنت.

## Build and test

Godot 4.8, no addons.

```
godot --path .                                                         # play on a computer
godot --headless --path . --import                                     # once, after cloning
godot --headless --path . --script res://tests/run.gd                  # rules, save, words
godot --headless --fixed-fps 60 --path . --script res://tests/play.gd  # the real scene with touches
```

`rules/` decides and knows nothing about the screen, `main.gd` plays back what was decided, `view.gd` draws it. The masters of the art are in `art_src/`.

## Credits

Game by [ahmed-progra](https://github.com/ahmed-progra). Code, pictures, fonts and sounds were made with the help of Claude; no outside art or recordings are in it. The sounds are placeholders. Made with [Godot Engine](https://godotengine.org), whose licenses are in [GODOT_LICENSE.txt](GODOT_LICENSE.txt).

The game itself has no open license yet: you may play and read it, all other rights are reserved.
