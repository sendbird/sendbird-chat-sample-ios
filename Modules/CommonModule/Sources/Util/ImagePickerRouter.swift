//
//  ImagePicker.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/22.
//

import UIKit
import PhotosUI
import UniformTypeIdentifiers

public struct ImagePickerMediaFile: Sendable {
    public let data: Data
    public let name: String
    public let mimeType: String
}

public protocol ImagePickerRouterDelegate: AnyObject {
    func imagePickerRouter(_ imagePickerRouter: ImagePickerRouter, didFinishPickingMediaFile mediaFile: ImagePickerMediaFile)
}

/// Picks a photo or a video from the photo library with `PHPickerViewController`,
/// or takes one with the camera with `UIImagePickerController`.
public class ImagePickerRouter: NSObject {

    typealias MediaFile = ImagePickerMediaFile

    public enum SourceType {
        case photoLibrary
        case photoCamera
        case videoCamera
    }

    public weak var delegate: ImagePickerRouterDelegate?

    private unowned let target: UIViewController

    private let sourceTypes: Set<SourceType>

    public init(target: UIViewController, sourceTypes: Set<SourceType>) {
        self.target = target
        self.sourceTypes = sourceTypes
        super.init()
    }

    public func presentAlert() {
        let alert = UIAlertController(title: "Attach file", message: nil, preferredStyle: .actionSheet)

        if sourceTypes.contains(.photoLibrary) {
            alert.addAction(UIAlertAction(title: "Choose from Library...", style: .default) { [weak self] _ in
                self?.presentPhotoLibraryPicker()
            })
        }

        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            if sourceTypes.contains(.photoCamera) {
                alert.addAction(UIAlertAction(title: "Take Photo...", style: .default) { [weak self] _ in
                    self?.presentCamera(mediaType: .image)
                })
            }

            if sourceTypes.contains(.videoCamera) {
                alert.addAction(UIAlertAction(title: "Take Video...", style: .default) { [weak self] _ in
                    self?.presentCamera(mediaType: .movie)
                })
            }
        }

        alert.addAction(UIAlertAction(title: "Close", style: .cancel))

        target.present(alert, animated: true)
    }

    /// The photo picker runs out of process and needs no photo library permission.
    private func presentPhotoLibraryPicker() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .any(of: [.images, .videos])
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        target.present(picker, animated: true)
    }

    private func presentCamera(mediaType: UTType) {
        let imagePicker = UIImagePickerController()
        imagePicker.sourceType = .camera
        imagePicker.mediaTypes = [mediaType.identifier]
        imagePicker.delegate = self
        target.present(imagePicker, animated: true)
    }

    private func finish(with mediaFile: MediaFile) {
        delegate?.imagePickerRouter(self, didFinishPickingMediaFile: mediaFile)
    }

}

// MARK: - PHPickerViewControllerDelegate

extension ImagePickerRouter: PHPickerViewControllerDelegate {

    public func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)

        guard let itemProvider = results.first?.itemProvider,
              let type = [UTType.movie, UTType.image].first(where: { itemProvider.hasItemConformingToTypeIdentifier($0.identifier) }),
              let fileType = itemProvider.registeredContentTypes(conformingTo: type).first else { return }

        if type == .image {
            // Photos are several megabytes. Send a smaller JPEG, like most chat apps do.
            itemProvider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
                guard let image = object as? UIImage, let jpeg = image.jpegDataForUpload() else { return }
                let mediaFile = MediaFile(data: jpeg, name: "\(UUID().uuidString).jpg", mimeType: "image/jpeg")
                DispatchQueue.main.async {
                    self?.finish(with: mediaFile)
                }
            }
            return
        }

        _ = itemProvider.loadDataRepresentation(for: fileType) { [weak self] data, _ in
            guard let data else { return }
            let fileName = "\(itemProvider.suggestedName ?? UUID().uuidString).\(fileType.preferredFilenameExtension ?? "dat")"
            let mediaFile = MediaFile(data: data, name: fileName, mimeType: fileType.preferredMIMEType ?? "application/octet-stream")
            DispatchQueue.main.async {
                self?.finish(with: mediaFile)
            }
        }
    }

}

// MARK: - UIImagePickerControllerDelegate & UINavigationControllerDelegate

extension ImagePickerRouter: UIImagePickerControllerDelegate & UINavigationControllerDelegate {

    public func imagePickerController(_ picker: UIImagePickerController,
                                      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        let mediaFile = extractMediaFile(from: info)

        picker.dismiss(animated: true) { [weak self] in
            guard let mediaFile else { return }
            self?.finish(with: mediaFile)
        }
    }

    public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: nil)
    }

    private func extractMediaFile(from info: [UIImagePickerController.InfoKey : Any]) -> MediaFile? {
        guard let identifier = info[.mediaType] as? String, let mediaType = UTType(identifier) else { return nil }

        if mediaType.conforms(to: .image) {
            guard let image = info[.originalImage] as? UIImage,
                  let imageData = image.jpegDataForUpload() else { return nil }
            return MediaFile(data: imageData, name: "\(UUID().uuidString).jpg", mimeType: "image/jpeg")
        } else if mediaType.conforms(to: .movie) {
            guard let videoURL = info[.mediaURL] as? URL,
                  let videoData = try? Data(contentsOf: videoURL) else { return nil }
            let mimeType = UTType(filenameExtension: videoURL.pathExtension)?.preferredMIMEType ?? "video/quicktime"
            return MediaFile(data: videoData, name: videoURL.lastPathComponent, mimeType: mimeType)
        }

        return nil
    }

}

// MARK: - UIImage

extension UIImage {
    /// Scales the image down to fit `maxDimension` points on its longer side and encodes it as JPEG,
    /// so photos upload quickly. Returns `nil` if the image cannot be encoded.
    func jpegDataForUpload(maxDimension: CGFloat = 1600, compressionQuality: CGFloat = 0.8) -> Data? {
        let longerSide = max(size.width, size.height)
        guard longerSide > maxDimension else { return jpegData(compressionQuality: compressionQuality) }
        let scale = maxDimension / longerSide
        let targetSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: compressionQuality)
    }
}
