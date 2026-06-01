//
//  MetadataView.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import SwiftUI

// MetadataField is reused inside ProjectDetailView for inline metadata presentation.
struct MetadataField: View {
    let title: String
    let value: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value ?? "-")
                .textSelection(.enabled)
                .padding(6)
                .background(Color.secondary.opacity(0.08))
                .cornerRadius(6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
