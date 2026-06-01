# LocalizeIt

LocalizeIt is a native macOS app for translating Apple String Catalogs
(`.xcstrings`) and App Store metadata with an on-device MLX model.

## Status

LocalizeIt is under active development. Translation runs locally on Apple
Silicon. App Store Connect integration is optional.

## Requirements

- macOS with Apple Silicon
- Xcode 26 or newer
- Xcode Metal Toolchain component
- Git LFS for downloading the local translation model

## Setup

1. Clone this repository.
2. Download the MLX model into an ignored local directory:

   ```sh
   git lfs install
   git clone https://huggingface.co/mlx-community/translategemma-4b-it-4bit \
     LocalizeIt/translategemma-4b-it-4bit
   ```

3. Install the Metal Toolchain component if Xcode has not installed it:

   ```sh
   xcodebuild -downloadComponent MetalToolchain
   ```

4. Open `LocalizeIt.xcodeproj` in Xcode and run the app.

The model is not committed or bundled with the source repository. At runtime,
LocalizeIt searches the app bundle, Application Support, and local development
paths for `translategemma-4b-it-4bit`.

Review the model card and license separately before redistributing model files:
[mlx-community/translategemma-4b-it-4bit](https://huggingface.co/mlx-community/translategemma-4b-it-4bit).

## App Store Connect

App Store metadata translation requires an App Store Connect API key ID,
issuer ID, and private `.p8` key. Never commit credentials or private key files.
Credentials are stored locally in macOS Keychain.

## Development

Resolve dependencies and build the Swift package:

```sh
swift build
```

The Xcode app target is the primary way to run the macOS app.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## License

LocalizeIt is available under the [MIT License](LICENSE).
