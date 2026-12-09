@testable import Radiactive
@testable import RadiacodeKit
import XCTest

final class ExportTests: XCTestCase {
    private let spectrum = Spectrum(duration: 120.5, a0: 3.1, a1: 2.37, a2: 0.0003, counts: [0, 4, 9, 2])
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    func testN42IsWellFormedAndCarriesBothMeasurements() throws {
        let background = Spectrum(duration: 600, a0: 3.1, a1: 2.37, a2: 0.0003, counts: [1, 1, 2, 0])
        let text = SpectrumExport.n42(spectrum, background: background, serialNumber: "RC-103-000123", endedAt: date)
        let document = try XMLDocument(xmlString: text)
        let root = try XCTUnwrap(document.rootElement())
        XCTAssertEqual(root.name, "RadInstrumentData")
        let measurements = root.elements(forName: "RadMeasurement")
        XCTAssertEqual(measurements.map { $0.elements(forName: "MeasurementClassCode").first?.stringValue }, ["Foreground", "Background"])
        let channelData = measurements[0].elements(forName: "Spectrum").first?.elements(forName: "ChannelData").first?.stringValue
        XCTAssertEqual(channelData, "0 4 9 2")
        XCTAssertEqual(measurements[0].elements(forName: "RealTimeDuration").first?.stringValue, "PT120.500S")
        XCTAssertEqual(root.elements(forName: "EnergyCalibration").first?.elements(forName: "CoefficientValues").first?.stringValue, "3.1 2.37 0.0003")
        XCTAssertEqual(root.elements(forName: "RadInstrumentInformation").first?.elements(forName: "RadInstrumentModelName").first?.stringValue, "RC-103")
    }

    func testSPEListsEveryChannel() {
        let lines = SpectrumExport.spe(spectrum, serialNumber: nil, endedAt: date).components(separatedBy: "\r\n")
        let data = lines.firstIndex(of: "$DATA:")!
        XCTAssertEqual(Array(lines[(data + 1)...(data + 5)]), ["0 3", "0", "4", "9", "2"])
        XCTAssertEqual(lines[lines.firstIndex(of: "$MEAS_TIM:")! + 1], "121 121")
    }
}
