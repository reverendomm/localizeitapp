# LocalizeIt - Developer Guide for Agents

## Project Overview
**LocalizeIt** is a native macOS application designed to streamline the localization process for iOS/macOS apps. It automates the translation of `.xcstrings` (String Catalogs) files and App Store metadata (descriptions, keywords, etc.) using local AI models powered by Apple's MLX framework.

## Technology Stack

### Core Frameworks
- **Language**: Swift 5.9+
- **UI Framework**: SwiftUI (macOS 14+ target)
- **Persistence**: SwiftData (`@Model`)
- **Concurrency**: Swift Concurrency (`async`/`await`, `Task`, `Actor`, `@MainActor`)

### State Management
- **Observation**: Uses the `@Observable` macro for state management. `ObservableObject` and `@Published` are deprecated.
- **View State**: `@State` and `@Binding` for local view state.

### AI & Machine Learning
- **Framework**: [MLX](https://github.com/ml-explore/mlx) (Apple Silicon optimized).
- **Libraries**: `mlx-swift-examples` (specifically `MLXLLM` and `MLXLMCommon`).
- **Model**: Uses `mlx-community/translategemma-4b-it-4bit` for on-device translation. Model files are installed locally and must not be committed.
- **Implementation**: `TranslationService.swift` manages model loading, caching, and inference.

### Networking & Security
- **App Store Connect API**: Custom implementation using `URLSession`.
- **Authentication**: JWT generation using `CryptoKit` (ES256 signing) for App Store Connect.
- **File System**: **Security-Scoped Bookmarks** are strictly required to maintain persistent access to user-selected files (e.g., `.xcstrings`) across app launches due to App Sandbox restrictions.

## Architecture
The project follows a standard **MVVM (Model-View-ViewModel)** architecture:

1.  **Models** (`LocalizeIt/Model/`):
    - `Project.swift`: SwiftData entity storing project settings and file paths.
    - `XCStrings.swift`: Codable structures for parsing String Catalogs.

2.  **ViewModels** (`LocalizeIt/ViewModels/`):
    - `ProjectViewModel.swift`: Manages business logic, interacts with Services, and exposes state to Views.

3.  **Services** (`LocalizeIt/Services/`):
    - `TranslationService.swift`: Handles AI model interactions.
    - `AppStoreConnectService.swift`: Handles API requests to App Store Connect.

4.  **Views** (`LocalizeIt/Views/`):
    - SwiftUI views reflecting the state.

## Key Implementation Details

### File Access (Crucial)
When accessing files outside the app's container (like the user's `.xcstrings` file), you **MUST** use Security-Scoped Bookmarks.
- **Saving**: Convert the URL to bookmark data and store it in the `Project` model.
- **Reading/Writing**: Resolve the bookmark data to a URL and call `startAccessingSecurityScopedResource()` before access and `stopAccessingSecurityScopedResource()` after.
- **Reference**: See `ProjectViewModel.withFileAccess` for the correct implementation pattern.

### MLX Integration
- The `TranslationService` loads the LLM into memory.
- **Memory Management**: The service listens for memory warnings and clears the cache if necessary. It sets a GPU cache limit.
- **Timeout**: Model loading has a timeout mechanism to prevent hanging.

### App Store Connect
- Requires Key ID, Issuer ID, and Private Key (PEM format).
- Credentials are stored in macOS Keychain through `AppStoreCredentialStore`.
- Legacy SwiftData credential fields remain temporarily so existing installations can migrate values into Keychain and clear the old records.

## Folder Structure
```
LocalizeIt/
├── LocalizeItApp.swift       # Entry point, SwiftData setup
├── ContentView.swift         # Root view
├── Model/                    # Data models (SwiftData, Codable)
├── ViewModels/               # Business logic
├── Services/                 # MLX, Networking, File handling
├── Views/                    # SwiftUI Views
└── Assets.xcassets/          # Images and colors
```

## Guidelines for Agents
1.  **SwiftUI**: Use modern SwiftUI patterns. **ALWAYS** use `@Observable` instead of `ObservableObject` for state management (ViewModels).
2.  **Error Handling**: detailed error messages are stored in ViewModels and displayed in the UI.
3.  **Concurrency**: Ensure UI updates happen on the `@MainActor`. Use `Task` for background work (ML inference, Network requests).
4.  **Dependencies**: Do not add new package dependencies without checking `Package.swift`. The project relies heavily on `mlx-swift-examples`.
