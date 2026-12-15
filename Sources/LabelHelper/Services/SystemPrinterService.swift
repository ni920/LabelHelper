import AppKit
import PDFKit
import LabelCore

enum SystemPrinterError: LocalizedError {
    case rasterConversionFailed
    case rw403bNotInstalled
    case cancelledOrFailed

    var errorDescription: String? {
        switch self {
        case .rasterConversionFailed:
            "Die Druckdaten konnten nicht für den macOS-Systemdruck vorbereitet werden."
        case .rw403bNotInstalled:
            "Im macOS-System ist kein RW403B eingerichtet. Verbinde den Drucker per USB, füge ihn unter Drucker & Scanner hinzu und stelle im Treiber den Medientyp auf Endlos/Continuous."
        case .cancelledOrFailed:
            "Der Systemdruck wurde abgebrochen oder ist fehlgeschlagen."
        }
    }
}

@MainActor
enum SystemPrinterService {
    static func print(_ raster: LabelRaster, format: LabelFormat) throws {
        guard let image = LabelPreviewRenderer.image(from: raster) else {
            throw SystemPrinterError.rasterConversionFailed
        }
        let info = try printInfo(format)
        let view = RasterPrintView(image: image, frame: NSRect(origin: .zero, size: info.paperSize))
        try run(NSPrintOperation(view: view, printInfo: info))
    }

    static func printBatch(_ jobs: [ProductLabelBatch.Job], format: LabelFormat) throws {
        let info = try printInfo(format)
        let pdf = try batchDocument(jobs, format: format)
        guard let operation = pdf.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false) else {
            throw SystemPrinterError.rasterConversionFailed
        }
        try run(operation)
    }

    // One physical page per copy. Keep the 8 dots/mm raster intact, including the cut strip.
    static func batchDocument(_ jobs: [ProductLabelBatch.Job], format: LabelFormat) throws -> PDFDocument {
        var box = CGRect(x: 0, y: 0, width: format.widthMM * 72 / 25.4, height: format.heightMM * 72 / 25.4)
        let data = NSMutableData()
        guard !jobs.isEmpty, let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            throw SystemPrinterError.rasterConversionFailed
        }
        var pages = 0
        for job in jobs {
            guard (1...(ProductLabelBatch.maximumLabels)).contains(job.quantity),
                  pages + job.quantity <= ProductLabelBatch.maximumLabels,
                  job.raster.width == format.widthDots, job.raster.height == format.heightDots,
                  let image = LabelPreviewRenderer.image(from: job.raster)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else { throw SystemPrinterError.rasterConversionFailed }
            for _ in 0..<job.quantity {
                context.beginPDFPage(nil)
                context.interpolationQuality = .none
                context.draw(image, in: box)
                context.endPDFPage()
            }
            pages += job.quantity
        }
        context.closePDF()
        guard let document = PDFDocument(data: data as Data), document.pageCount == pages else {
            throw SystemPrinterError.rasterConversionFailed
        }
        return document
    }

    private static func printInfo(_ format: LabelFormat) throws -> NSPrintInfo {
        guard let printerName = NSPrinter.printerNames.first(where: isRW403BPrinter),
              let printer = NSPrinter(name: printerName) else {
            throw SystemPrinterError.rw403bNotInstalled
        }
        let millimetersToPoints = 72.0 / 25.4
        let paperSize = NSSize(
            width: format.widthMM * millimetersToPoints,
            height: format.heightMM * millimetersToPoints
        )
        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        printInfo.printer = printer
        printInfo.paperSize = paperSize
        printInfo.orientation = .portrait
        printInfo.topMargin = 0
        printInfo.bottomMargin = 0
        printInfo.leftMargin = 0
        printInfo.rightMargin = 0
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .fit
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = true

        return printInfo
    }

    private static func run(_ operation: NSPrintOperation) throws {
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        guard operation.run() else {
            throw SystemPrinterError.cancelledOrFailed
        }
    }

    private static func isRW403BPrinter(_ name: String) -> Bool {
        let normalized = name.lowercased().replacingOccurrences(of: "-", with: "")
        return normalized.contains("rw403b") || normalized.contains("munbyn")
    }
}

private final class RasterPrintView: NSView {
    private let image: NSImage

    init(image: NSImage, frame: NSRect) {
        self.image = image
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()
        image.draw(
            in: bounds,
            from: NSRect(origin: .zero, size: image.size),
            operation: .copy,
            fraction: 1,
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.none]
        )
    }
}
