//
//  SharedViews.swift
//  MyApp
//

import SwiftUI
import UIKit

/// Explains why AI features are switched off, shown at the top of a form.
struct AIUnavailableBanner: View {
    let reason: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("Chef's AI is off").font(.headline)
                Text(reason).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "sparkles").foregroundStyle(.orange)
        }
    }
}

/// Five tappable stars. Tapping the current value clears it.
struct StarPicker: View {
    @Binding var stars: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...5, id: \.self) { value in
                Button {
                    stars = stars == value ? 0 : value
                } label: {
                    Image(systemName: value <= stars ? "star.fill" : "star")
                        .font(.title2)
                        .foregroundStyle(Color.star)
                }
                .buttonStyle(.plain)
            }
        }
        // VoiceOver: one "Rating" control; swipe up or down to change it.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(stars == 0 ? "Not rated" : "\(stars) of 5 stars")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: stars = min(5, stars + 1)
            case .decrement: stars = max(0, stars - 1)
            @unknown default: break
            }
        }
    }
}

extension Color {
    /// Star colour with enough contrast: deep amber on light backgrounds, yellow on dark.
    static let star = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? .systemYellow
            : UIColor(red: 0.72, green: 0.45, blue: 0.0, alpha: 1)
    })
}

/// Small read-only star row for lists.
struct StarsLabel: View {
    let stars: Int

    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { value in
                Image(systemName: value <= stars ? "star.fill" : "star")
            }
        }
        .font(.caption2)
        .foregroundStyle(Color.star)
        .accessibilityElement()
        .accessibilityLabel("\(stars) of 5 stars")
    }
}

enum PhotoTools {
    /// Shrinks a photo so it stays small in the database.
    static func downscaledJPEG(_ data: Data, maxSide: CGFloat = 1600) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }

    /// Upright CGImage for the AI model (UIImage handles the photo's rotation when redrawn).
    static func cgImage(from data: Data) -> CGImage? {
        guard let jpeg = downscaledJPEG(data, maxSide: 1024) else { return nil }
        return UIImage(data: jpeg)?.cgImage
    }
}

/// System camera screen. Returns the photo as JPEG data, or nil if cancelled.
/// Only show this when `CameraPicker.isAvailable` (the simulator has no camera).
struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (Data?) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (Data?) -> Void
        init(onFinish: @escaping (Data?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            onFinish(image?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}
