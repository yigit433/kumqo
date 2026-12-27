<p align="center"><img src="Resources/Brand/NashiIcon.png" width="128" alt="Kumqo"></p>
<h1 align="center">Kumqo</h1>

[Türkçe](README.tr.md)

Kumqo is a macOS file converter and editor: drag files, hold a key, drop them on the wheel. It is a fork of [Nashi](https://github.com/orkunisitmak/nashi-app) by Orkun Işıtmak and contributors, and keeps all of its tools.

## What Kumqo adds: recipes

A recipe chains several steps and runs them in one move. Hold **⌥ Option** while dragging files to open the recipe wheel, or use the Recipes row on Home. Only the finished file is saved, beside the original; the original is never changed.

| Recipe | Steps | Works with |
| --- | --- | --- |
| Ready for web | Longest edge 1920 px → WebP → at most 500 KB → remove metadata | JPG, PNG, WebP, HEIC, TIFF |
| Fit for email | At most 10 MB per file | Images, PDF, audio, video |
| Clean private data | Remove metadata | Images, PDF, audio, video |

Make your own in **Settings › Recipes**: duplicate a built-in recipe or start from an empty one, then add, reorder and remove steps (crop to shape, limit dimensions, convert, limit file size, remove metadata).

## Build

Needs an Apple Silicon Mac with macOS 13 or later.

```sh
swift build --product Kumqo
scripts/setup-exiftool.sh
scripts/build-app.sh
```

WebP output and media files need FFmpeg, and removing image metadata needs ExifTool.

## Notes for contributors

- Internal module names (`NashiCore`, `NashiApp`, …) are unchanged so that fixes from Nashi stay easy to merge.
- Automatic updates are off: Kumqo has no release feed of its own yet.
- The Windows app in `windows/` and the pages in `docs/` are still Nashi's.

## License

MIT, as in Nashi. See [LICENSE](LICENSE) and [THIRD-PARTY-NOTICES.txt](Resources/THIRD-PARTY-NOTICES.txt).
