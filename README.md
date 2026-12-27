<p align="center"><img src="Resources/Brand/KumqoIcon.png" width="128" alt="Kumqo"></p>
<h1 align="center">Kumqo</h1>

[Türkçe](README.tr.md)

Kumqo is a macOS file converter and editor: drag files, hold a key, drop them on the wheel. It is a fork of [Nashi](https://github.com/orkunisitmak/nashi-app) by Orkun Işıtmak and contributors, and keeps all of its tools.

## What Kumqo adds: recipes

A recipe chains several steps and runs them in one move. Hold **⌥ Option** while dragging files to open the recipe wheel, or pick Recipes above the wheel on Home. Only the finished file is saved, beside the original; the original is never changed.

| Recipe | Steps | Works with |
| --- | --- | --- |
| Ready for web | Longest edge 1920 px → WebP → at most 500 KB → remove metadata | JPG, PNG, WebP, HEIC, TIFF |
| Fit for email | At most 10 MB per file | Images, PDF, audio, video |
| Clean private data | Remove metadata | Images, PDF, audio, video |

Make your own in **Settings › Recipes**: duplicate a built-in recipe or start from an empty one, then add, reorder and remove steps (crop to shape, limit dimensions, convert, limit file size, remove metadata).

### Magic folders

Give a folder a recipe in **Settings › Magic folders** and Kumqo runs it on every new file you put there. Results go to a `Kumqo` folder inside it; originals and files that were already there are left alone. Kumqo has to be running: files that arrive while it is closed are handled the next time you open it.

## Download

[Download Kumqo for Mac](https://github.com/yigit433/kumqo/releases/latest/download/Kumqo-macOS-arm64.zip) (Apple silicon, macOS 13 or later). Kumqo is not notarized by Apple: on first launch, open System Settings › Privacy & Security and choose **Open Anyway**. New versions download in the background and install when you restart or quit Kumqo.

## Build

Needs an Apple Silicon Mac with macOS 13 or later.

```sh
swift build --product Kumqo
scripts/setup-exiftool.sh
scripts/build-app.sh
```

WebP output and media files need FFmpeg, and removing image metadata needs ExifTool.

## Notes for contributors

- Releases and the update feed live in this repository. Releasing is described in [CONTRIBUTING.md](CONTRIBUTING.md).
- `windows/` holds the inherited Windows app. It carries the Kumqo name but has not been built or tested since the rename.

## License

MIT, as in Nashi. See [LICENSE](LICENSE) and [THIRD-PARTY-NOTICES.txt](Resources/THIRD-PARTY-NOTICES.txt).
