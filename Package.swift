// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LocalizeIt",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "LocalizeIt", targets: ["LocalizeIt"])
    ],
    dependencies: [
        .package(url: "https://github.com/ml-explore/mlx-swift", from: "0.30.2"),
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", branch: "main"),
    ],
    targets: [
        .target(
            name: "LocalizeIt",
            dependencies: [
                .product(name: "MLX", package: "mlx-swift"),
                .product(name: "MLXFast", package: "mlx-swift"),
                .product(name: "MLXNN", package: "mlx-swift"),
                .product(name: "MLXOptimizers", package: "mlx-swift"),
                .product(name: "MLXRandom", package: "mlx-swift"),
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
            ],
            path: "LocalizeIt",
            exclude: [
                "LocalizeIt.entitlements"
            ],
            resources: [
                .process("Assets.xcassets")
            ]
        )
    ]
)
