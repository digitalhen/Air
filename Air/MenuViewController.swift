//
//  MenuViewController.swift
//  Air
//
//  Created by Gabriel Lewis on 11/17/18.
//  Copyright © 2018 gabriel.lewis. All rights reserved.
//

import Cocoa

class MenuViewController: NSViewController {
    
    var formatter: DateFormatter = {
       let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
    
    @IBOutlet weak var dateLabel: NSTextField?
    @IBOutlet weak var zipcodeLabel: NSTextField!

    private var sparkline: SparklineView?

    var date: Date = Date()
    override func viewDidLoad() {
        super.viewDidLoad()
        let date = formatter.string(from: self.date)
        self.dateLabel?.cell?.title = date
        zipcodeLabel.delegate = self
        self.zipcodeLabel.cell?.title = UserDefaults.standard.zipcode ?? AirQuality.defaultZipcode

        setupChart()
        updateChart()
    }

    /// Grows the popover and adds the trend chart in the new space above the
    /// existing controls. Subview autoresizing is turned off so the fixed-frame
    /// controls from the xib stay exactly where they are.
    private func setupChart() {
        let extra: CGFloat = 96
        view.autoresizesSubviews = false
        var frame = view.frame
        frame.size.height += extra
        view.frame = frame

        let chart = SparklineView(frame: NSRect(x: 12,
                                                y: view.bounds.height - extra + 6,
                                                width: view.bounds.width - 24,
                                                height: extra - 16))
        chart.autoresizingMask = [.width, .minYMargin]
        view.addSubview(chart)
        self.sparkline = chart
    }

    func updateChart() {
        sparkline?.readings = AQIHistory.shared.readings
    }
    
    @IBAction func quit(_ sender: NSButton) {
        NSApplication.shared.terminate(self)
    }
    
    @IBAction func zipcodeDidChange(_ sender: NSTextField) {
        guard let text = sender.cell?.title else { return }
        guard validZipCode(postalCode: text) else { return }
        UserDefaults.standard.zipcode = text
        UserDefaults.standard.synchronize()
    }
    
    func textFieldDidChange(_ sender: NSTextField) {
        guard let text = sender.cell?.title else { return }
        guard validZipCode(postalCode: text) else { return }
        UserDefaults.standard.zipcode = text
        UserDefaults.standard.synchronize()
        refresh()
    }
    
    
    @IBAction func refreshCode(_ sender: Any) {
        refresh()
    }
    
    @objc func refresh() {
        AppDelegate.shared?.updateAirQuality()
    }
    
    func validZipCode(postalCode:String)->Bool{
        let postalcodeRegex = "^[0-9]{5}(-[0-9]{4})?$"
        let pinPredicate = NSPredicate(format: "SELF MATCHES %@", postalcodeRegex)
        let bool = pinPredicate.evaluate(with: postalCode) as Bool
        return bool
    }
    
    func updateDateLabel() {
        self.date = Date()
        let dateString = formatter.string(from: date)
        self.dateLabel?.cell?.title = "\(dateString)"
    }
}

extension MenuViewController: NSTextFieldDelegate {
    public override func controlTextDidChange(_ obj: Notification) {
        if let textField = obj.object as? NSTextField, self.zipcodeLabel.identifier == textField.identifier {
            guard validZipCode(postalCode: textField.stringValue) else { return }
            UserDefaults.standard.zipcode = textField.stringValue
            UserDefaults.standard.synchronize()
            refresh()
        }
    }
}


/// A small trend chart of recent AQI readings, drawn with Core Graphics so it
/// adds no dependencies and keeps the app's deployment target and universal build.
final class SparklineView: NSView {

    var readings: [AQIReading] = [] {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        // Card background + border.
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        NSColor.textBackgroundColor.setFill()
        card.fill()
        card.lineWidth = 1
        NSColor.separatorColor.setStroke()
        card.stroke()

        guard readings.count >= 2 else {
            drawMessage("Collecting air quality history…", atTop: false)
            return
        }

        let plot = bounds.insetBy(dx: 8, dy: 10)
        let values = readings.map { CGFloat($0.aqi) }
        // Floor the scale at 50 so a stretch of "Good" readings isn't blown up to full height.
        let scale = max(values.max() ?? 1, 50)

        func point(_ i: Int) -> NSPoint {
            let x = plot.minX + plot.width * CGFloat(i) / CGFloat(readings.count - 1)
            let y = plot.minY + plot.height * (values[i] / scale)
            return NSPoint(x: x, y: y)
        }

        // Filled area under the line.
        let area = NSBezierPath()
        area.move(to: NSPoint(x: plot.minX, y: plot.minY))
        for i in readings.indices { area.line(to: point(i)) }
        area.line(to: NSPoint(x: plot.maxX, y: plot.minY))
        area.close()
        NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
        area.fill()

        // Trend line.
        let line = NSBezierPath()
        line.lineWidth = 1.5
        line.move(to: point(0))
        for i in 1..<readings.count { line.line(to: point(i)) }
        NSColor.controlAccentColor.setStroke()
        line.stroke()

        // Dot on the latest reading, colored by its category.
        let last = readings.count - 1
        let p = point(last)
        SparklineView.color(forCategory: readings[last].categoryNumber).setFill()
        NSBezierPath(ovalIn: NSRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)).fill()

        drawMessage("AQI \(readings[last].aqi) · last \(readings.count)", atTop: true)
    }

    private func drawMessage(_ text: String, atTop: Bool) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedStringKey: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: style
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let y = atTop ? bounds.maxY - size.height - 4 : bounds.midY - size.height / 2
        let rect = NSRect(x: bounds.minX, y: y, width: bounds.width, height: size.height)
        (text as NSString).draw(in: rect, withAttributes: attrs)
    }

    /// Matches the menu-bar color scale used in AppDelegate.
    static func color(forCategory number: Int) -> NSColor {
        switch number {
        case 0, 1: return .systemGreen
        case 2: return .systemYellow
        case 3: return .systemOrange
        case 4: return .systemRed
        case 5: return .systemPurple
        case 6: return NSColor(red: 0.49, green: 0.0, blue: 0.13, alpha: 1)
        default: return .systemGray
        }
    }
}
