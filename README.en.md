# Naming

[한국어](README.md) | English

Naming is a macOS app that lets you preview and rename multiple files and folders at once. The app interface is currently in Korean.

**Current release: v0.1.0 pre-release.** This is an early version. Please try it with copies before using it on important files.

## Download

Download [Naming for Apple Silicon](https://github.com/OGVR/Naming/releases), open the DMG, and drag `Naming.app` to the Applications folder. The app requires an Apple Silicon Mac running macOS 12 or later. The published v0.1.0 release is signed with a Developer ID and notarized by Apple; v0.2.0 is being prepared.

## Features

- Replace, add, or remove text; organize numbers; add numbering; and change file extensions.
- Preview changes and undo the most recent operation.
- Browse files and folders, and save copies or results in a separate folder.
- Convert Korean filenames to a format intended for Windows compatibility.
- Check for new releases at startup and offer to open the download page. Updates are installed manually; the check is skipped if offline.

Korean filename normalization can change depending on the storage device or how files are transferred. Test with copies of important files first.

## Share your feedback

Your ideas can help make Naming better. Please share any issues, suggestions, or features you would like to see on [GitHub Issues](https://github.com/OGVR/Naming/issues). All feedback is welcome.

## Build for development

You need an Apple Silicon Mac running macOS 12 or later and Xcode or Xcode Command Line Tools. From the project folder, run:

```sh
./scripts/build.sh
```

Open `build/Naming.app` in Finder. The script does not overwrite an existing build; move or delete it before building again. Development builds use a local signature and are not the notarized release.

## Run checks

```sh
./scripts/check.sh
```

The checks use temporary files to test folder structure, protection of existing files, failures and undo, Korean filename normalization, and version comparisons. They do not test the interface or every storage device.

## Project files

- `Naming.swift`: app source code
- `Info.plist`: app settings
- `assets/`: app icon and support QR image
- `scripts/`: build and check scripts
- `tests/`: safety checks
- `build/` and `local-artifacts/`: local files excluded from GitHub

See [CONTRIBUTING.md](CONTRIBUTING.md) for contributions and [SECURITY.md](SECURITY.md) for reporting security issues. These documents are currently in Korean.

## License

Naming is available under the [MIT License](LICENSE). Please retain the copyright and license notices when using or sharing the code.
