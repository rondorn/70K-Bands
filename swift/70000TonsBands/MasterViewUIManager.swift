//
//  MasterViewUIManager.swift
//  70K Bands
//
//  Created by Refactoring
//  Copyright (c) 2026 Ron Dorn. All rights reserved.
//

import Foundation
import UIKit

/// Constraints that hold the unscheduled band name in its column on a closed Duo.
private final class ClosedDuoBandNameColumnBox: NSObject {
    let leading: NSLayoutConstraint
    let fillToIcon: NSLayoutConstraint
    let preferColumnWidth: NSLayoutConstraint
    let maxWidth: NSLayoutConstraint
    let top: NSLayoutConstraint
    let height: NSLayoutConstraint

    init(
        leading: NSLayoutConstraint,
        fillToIcon: NSLayoutConstraint,
        preferColumnWidth: NSLayoutConstraint,
        maxWidth: NSLayoutConstraint,
        top: NSLayoutConstraint,
        height: NSLayoutConstraint
    ) {
        self.leading = leading
        self.fillToIcon = fillToIcon
        self.preferColumnWidth = preferColumnWidth
        self.maxWidth = maxWidth
        self.top = top
        self.height = height
    }

    /// Horizontal column only. The vertical pin is shared with icon alignment and
    /// stays in place so unfolding does not drop the name.
    var horizontal: [NSLayoutConstraint] {
        [leading, fillToIcon, preferColumnWidth, maxWidth]
    }
}

private enum ClosedDuoBandNameFitFlag {
    static var column: UInt8 = 0
}

/// Holds the unscheduled band name at its storyboard vertical frame so the
/// priority icon can center on it without dragging the text.
private final class BandNameVerticalPin: NSObject {
    let top: NSLayoutConstraint
    let height: NSLayoutConstraint
    init(top: NSLayoutConstraint, height: NSLayoutConstraint) {
        self.top = top
        self.height = height
    }
}

private enum BandNameVerticalPinFlag {
    static var pin: UInt8 = 0
}

/// Band-list-only vertical link from the no-schedule priority icon to the name.
/// Schedule rows put the storyboard constraints back, so the calendar list is unchanged.
private final class BandListIconAlignment: NSObject {
    let centerOnName: NSLayoutConstraint
    let height: NSLayoutConstraint
    let storyboardCenterY: NSLayoutConstraint?
    let storyboardTop: NSLayoutConstraint?
    init(
        centerOnName: NSLayoutConstraint,
        height: NSLayoutConstraint,
        storyboardCenterY: NSLayoutConstraint?,
        storyboardTop: NSLayoutConstraint?
    ) {
        self.centerOnName = centerOnName
        self.height = height
        self.storyboardCenterY = storyboardCenterY
        self.storyboardTop = storyboardTop
    }
}

private enum BandListIconAlignmentFlag {
    static var box: UInt8 = 0
}

/// iPad / open Duo: unscheduled name ends at the priority icon.
private final class WideBandNameColumnBox: NSObject {
    let leading: NSLayoutConstraint
    let trailing: NSLayoutConstraint
    /// Required cap so a long title cannot grow past the icon when its
    /// intrinsic width fights the trailing pin.
    let maximumWidth: NSLayoutConstraint
    init(
        leading: NSLayoutConstraint,
        trailing: NSLayoutConstraint,
        maximumWidth: NSLayoutConstraint
    ) {
        self.leading = leading
        self.trailing = trailing
        self.maximumWidth = maximumWidth
    }
}

private enum WideBandNameColumnFlag {
    static var box: UInt8 = 0
}

/// UI Manager for MasterViewController
/// Handles cell configuration, table view helpers, and UI updates
class MasterViewUIManager {
    
    // MARK: - Dependencies
    private let schedule: scheduleHandler
    private let dataHandle: dataHandler
    private let priorityManager: SQLitePriorityManager
    private let attendedHandle: ShowsAttended
    
    // MARK: - Initialization
    init(
        schedule: scheduleHandler,
        dataHandle: dataHandler,
        priorityManager: SQLitePriorityManager,
        attendedHandle: ShowsAttended
    ) {
        self.schedule = schedule
        self.dataHandle = dataHandle
        self.priorityManager = priorityManager
        self.attendedHandle = attendedHandle
    }
    
    // MARK: - Cell Configuration
    
    /// Configures a table view cell at the given index path
    /// Uses cached data when available, otherwise falls back to direct data access
    /// - Parameters:
    ///   - cell: The cell to configure
    ///   - indexPath: The index path of the cell
    ///   - bands: The bands array to use for data
    ///   - sortBy: The current sort order
    func configureCell(
        _ cell: UITableViewCell,
        atIndexPath indexPath: IndexPath,
        bands: [String],
        sortBy: String
    ) {
        // Add comprehensive bounds checking to prevent crash
        guard indexPath.row >= 0 else {
            print("ERROR: Negative index \(indexPath.row) in configureCell")
            applyUsableWidthInsets(to: cell, hideSeparator: false)
            return
        }
        
        guard indexPath.row < bands.count else {
            print("ERROR: Index \(indexPath.row) out of bounds for bands array (count: \(bands.count))")
            // Set default separator style and return early
            applyUsableWidthInsets(to: cell, hideSeparator: false)
            return
        }
        
        // Ensure bands array is not empty
        guard !bands.isEmpty else {
            print("ERROR: Bands array is empty in configureCell - this may happen during data refresh")
            applyUsableWidthInsets(to: cell, hideSeparator: false)
            return
        }
        
        // PERFORMANCE FIX: Use cached cell data to prevent database lookups during scrolling
        if let cachedData = CellDataCache.shared.getCellData(at: indexPath.row) {
            // Configure cell with pre-computed cached data (NO database calls!)
            configureCellFromCache(cell, with: cachedData, bands: bands, indexPath: indexPath)
        } else {
            // Fallback: Use original method if cache miss (shouldn't happen with proper preload)
            getCellValue(indexPath.row, schedule: schedule, sortBy: sortBy, cell: cell, dataHandle: dataHandle, priorityManager: priorityManager, attendedHandle: attendedHandle)
        }
        
        // Configure separator immediately to avoid async access issues
        // Hide separator for band names only (plain strings without time index)
        let bandEntry = bands[indexPath.row]
        let isScheduledEvent = bandEntry.contains(":") && bandEntry.components(separatedBy: ":").first?.doubleValue != nil
        
        applyUsableWidthInsets(to: cell, hideSeparator: !isScheduledEvent)
    }

    /// Day column stays in the usable content area. Separators stop before the reserved side icons.
    func applyUsableWidthInsets(to cell: UITableViewCell, hideSeparator: Bool) {
        let dayTrailing = DeviceSizeManager.shared.trailingUsableInset
        let separatorTrailing = DeviceSizeManager.shared.separatorTrailingInsetForReservedChrome
        if hideSeparator {
            cell.separatorInset = UIEdgeInsets(top: 0, left: cell.bounds.size.width, bottom: 0, right: 0)
        } else {
            cell.separatorInset = UIEdgeInsets(top: 0, left: 15, bottom: 0, right: separatorTrailing)
        }
        insetDayColumn(of: cell, trailing: dayTrailing)
        insetClosedDuoBandListPriorityIcon(of: cell)
        fitClosedDuoUnscheduledBandName(of: cell)
        alignBandListPriorityIconWithName(of: cell)
        fitWideBandListNameColumn(of: cell)
    }

    /// Storyboard: contentView.trailingMargin = rankImage.trailing - 6 (id Pzs-Qh-pAZ).
    private static let bandListPriorityIconStoryboardTrailingConstant: CGFloat = -6

    /// Closed Duo band list only: nudge the no-schedule priority icon (tag 7)
    /// off the cover chrome. The safe area already clears that column, so the
    /// nudge stays small — a large one lands the icon on the band name.
    /// Schedule rows, calendar, and other devices keep the storyboard constant.
    private func insetClosedDuoBandListPriorityIcon(of cell: UITableViewCell) {
        guard let icon = cell.viewWithTag(7) else { return }
        let extra = SplitViewLayoutPolicy.closedDuoBandListPriorityIconExtraTrailingInset(
            hingeAvailable: DeviceSizeManager.shared.hingeAvailable,
            isHingeClosed: DeviceSizeManager.shared.isHingeClosed
        )
        let storyboard = Self.bandListPriorityIconStoryboardTrailingConstant
        for constraint in cell.contentView.constraints {
            let pinsIconToTrailing =
                (constraint.firstItem === cell.contentView
                    && (constraint.firstAttribute == .trailing || constraint.firstAttribute == .trailingMargin)
                    && constraint.secondItem === icon
                    && (constraint.secondAttribute == .trailing || constraint.secondAttribute == .trailingMargin))
                || (constraint.firstItem === icon
                    && (constraint.firstAttribute == .trailing || constraint.firstAttribute == .trailingMargin)
                    && constraint.secondItem === cell.contentView
                    && (constraint.secondAttribute == .trailing || constraint.secondAttribute == .trailingMargin))
            if pinsIconToTrailing {
                if constraint.firstItem === cell.contentView {
                    constraint.constant = storyboard + extra
                } else {
                    constraint.constant = -storyboard - extra
                }
            }
        }
    }

    /// Closed Duo only: keep the unscheduled name (tag 12) in the width before the
    /// priority icon and scale the 25pt face down (to the storyboard 9pt floor)
    /// so a long name does not draw through the icon. The label has no storyboard
    /// width constraint, so a frame write does not survive the next layout pass.
    /// iPad and open Duo use a separate column that stops at the icon. A regular
    /// iPhone keeps the storyboard frame.
    private func fitClosedDuoUnscheduledBandName(of cell: UITableViewCell) {
        guard let label = cell.viewWithTag(12) as? UILabel else { return }
        let closed = DeviceSizeManager.shared.hingeAvailable && DeviceSizeManager.shared.isHingeClosed
        guard closed, let icon = cell.viewWithTag(7) else {
            restoreUnscheduledBandNameColumnIfNeeded(label)
            return
        }
        if objc_getAssociatedObject(label, &ClosedDuoBandNameFitFlag.column) == nil {
            installClosedDuoBandNameColumn(on: label, icon: icon, in: cell.contentView)
        }
        label.font = UIFont.boldSystemFont(ofSize: SplitViewLayoutPolicy.unscheduledBandNamePointSize)
        label.preferredMaxLayoutWidth = 0
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = SplitViewLayoutPolicy.unscheduledBandNameMinimumScaleFactor
        label.baselineAdjustment = .alignCenters
        label.allowsDefaultTighteningForTruncation = true
    }

    private func installClosedDuoBandNameColumn(
        on label: UILabel,
        icon: UIView,
        in contentView: UIView
    ) {
        let leadingConstant = (label.frame.minX > 0.5 && label.frame.minX < 24)
            ? label.frame.minX
            : SplitViewLayoutPolicy.unscheduledBandNameNibLeading
        let pin = ensureBandNameVerticalPin(label, in: contentView)
        let gap = SplitViewLayoutPolicy.closedDuoBandNameToPriorityIconGap

        let leading = label.leadingAnchor.constraint(
            equalTo: contentView.leadingAnchor,
            constant: leadingConstant
        )
        // Sit against the priority icon. Priority 999 loses only to the
        // storyboard width cap, so the name never grows past an iPhone column
        // and never draws through the icon.
        let fillToIcon = label.trailingAnchor.constraint(
            equalTo: icon.leadingAnchor,
            constant: -gap
        )
        fillToIcon.priority = UILayoutPriority(999)
        let preferColumnWidth = label.widthAnchor.constraint(
            equalToConstant: SplitViewLayoutPolicy.unscheduledBandNameNibWidth
        )
        preferColumnWidth.priority = UILayoutPriority(750)
        let maxWidth = label.widthAnchor.constraint(
            lessThanOrEqualToConstant: SplitViewLayoutPolicy.unscheduledBandNameNibWidth
        )

        let box = ClosedDuoBandNameColumnBox(
            leading: leading,
            fillToIcon: fillToIcon,
            preferColumnWidth: preferColumnWidth,
            maxWidth: maxWidth,
            top: pin.top,
            height: pin.height
        )
        NSLayoutConstraint.activate(box.horizontal)
        // The column constraints decide the width. A long name must not push
        // the icon or paint through it; the font scales inside that width.
        label.setContentCompressionResistancePriority(UILayoutPriority(200), for: .horizontal)
        label.setContentHuggingPriority(UILayoutPriority(200), for: .horizontal)
        objc_setAssociatedObject(label, &ClosedDuoBandNameFitFlag.column, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    /// Undo a closed-Duo column after the cover opens. Labels that never received
    /// the column are not touched, so a normal iPhone keeps its storyboard frame.
    private func restoreUnscheduledBandNameColumnIfNeeded(_ label: UILabel) {
        guard let box = objc_getAssociatedObject(label, &ClosedDuoBandNameFitFlag.column) as? ClosedDuoBandNameColumnBox else {
            return
        }
        NSLayoutConstraint.deactivate(box.horizontal)
        objc_setAssociatedObject(label, &ClosedDuoBandNameFitFlag.column, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        var frame = label.frame
        frame.origin.x = SplitViewLayoutPolicy.unscheduledBandNameNibLeading
        frame.origin.y = box.top.constant
        frame.size.width = SplitViewLayoutPolicy.unscheduledBandNameNibWidth
        frame.size.height = box.height.constant
        label.frame = frame
        label.adjustsFontSizeToFitWidth = false
        label.minimumScaleFactor = 0
        label.baselineAdjustment = .alignBaselines
        label.allowsDefaultTighteningForTruncation = false
    }

    /// Pins the unscheduled name to the vertical frame it already has.
    /// Created once and shared by the closed-Duo column and the icon alignment.
    private func ensureBandNameVerticalPin(_ label: UILabel, in contentView: UIView) -> BandNameVerticalPin {
        if let existing = objc_getAssociatedObject(label, &BandNameVerticalPinFlag.pin) as? BandNameVerticalPin {
            return existing
        }
        let top = label.topAnchor.constraint(equalTo: contentView.topAnchor, constant: label.frame.minY)
        let height = label.heightAnchor.constraint(
            equalToConstant: label.frame.height > 1 ? label.frame.height : 33
        )
        NSLayoutConstraint.activate([top, height])
        let pin = BandNameVerticalPin(top: top, height: height)
        objc_setAssociatedObject(label, &BandNameVerticalPinFlag.pin, pin, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return pin
    }

    /// Band list only: the no-schedule priority icon (tag 7) is centered on the
    /// full row, so it hangs below the name. Center it on the name instead.
    /// Schedule rows turn that link off and put the storyboard top and centerY
    /// back. The calendar list icon is tag 5 and is never moved.
    private func alignBandListPriorityIconWithName(of cell: UITableViewCell) {
        guard let icon = cell.viewWithTag(7),
              let name = cell.viewWithTag(12) as? UILabel else { return }
        let bandListRow = !name.isHidden
        if let box = objc_getAssociatedObject(icon, &BandListIconAlignmentFlag.box) as? BandListIconAlignment {
            applyBandListIconAlignment(box, bandListRow: bandListRow, name: name, in: cell.contentView)
            return
        }
        guard bandListRow else { return }
        _ = ensureBandNameVerticalPin(name, in: cell.contentView)
        let storyboard = storyboardPriorityIconVerticalConstraints(icon, in: cell.contentView)
        let centerOnName = icon.centerYAnchor.constraint(equalTo: name.centerYAnchor)
        // Storyboard width is 30. The old top+centerY pair stretched the view
        // taller than the artwork; a matching height keeps the glyph square
        // and its middle on the text.
        let height = icon.heightAnchor.constraint(equalToConstant: 30)
        let box = BandListIconAlignment(
            centerOnName: centerOnName,
            height: height,
            storyboardCenterY: storyboard.centerY,
            storyboardTop: storyboard.top
        )
        objc_setAssociatedObject(icon, &BandListIconAlignmentFlag.box, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        applyBandListIconAlignment(box, bandListRow: true, name: name, in: cell.contentView)
    }

    private func applyBandListIconAlignment(
        _ box: BandListIconAlignment,
        bandListRow: Bool,
        name: UILabel,
        in contentView: UIView
    ) {
        if bandListRow {
            _ = ensureBandNameVerticalPin(name, in: contentView)
            box.storyboardCenterY?.isActive = false
            box.storyboardTop?.isActive = false
            box.height.isActive = true
            box.centerOnName.isActive = true
        } else {
            box.centerOnName.isActive = false
            box.height.isActive = false
            box.storyboardCenterY?.constant = 0
            box.storyboardCenterY?.isActive = true
            box.storyboardTop?.isActive = true
        }
    }

    /// Storyboard centerY is to the full-cell label (tag 1), not the band name.
    private func storyboardPriorityIconVerticalConstraints(
        _ icon: UIView,
        in contentView: UIView
    ) -> (centerY: NSLayoutConstraint?, top: NSLayoutConstraint?) {
        var centerY: NSLayoutConstraint?
        var top: NSLayoutConstraint?
        for constraint in contentView.constraints {
            let iconIsFirst = constraint.firstItem === icon
            let iconIsSecond = constraint.secondItem === icon
            guard iconIsFirst || iconIsSecond else { continue }
            if constraint.firstAttribute == .centerY && constraint.secondAttribute == .centerY {
                let other = (iconIsFirst ? constraint.secondItem : constraint.firstItem) as? UIView
                if other?.tag != 12 {
                    centerY = constraint
                }
            } else if iconIsFirst && constraint.firstAttribute == .top {
                top = constraint
            } else if iconIsSecond && constraint.secondAttribute == .top {
                top = constraint
            }
        }
        return (centerY, top)
    }

    /// iPad and open Duo: stop the unscheduled name at the priority icon.
    /// iPad sets the face from the measured column (portrait was ignoring
    /// scale-to-fit). Duo keeps the 25pt face and lets it scale to 9pt so a
    /// measured constant cannot collapse the priority icon. Closed Duo keeps
    /// its own column. A regular iPhone keeps the storyboard frame.
    private func fitWideBandListNameColumn(of cell: UITableViewCell) {
        guard let label = cell.viewWithTag(12) as? UILabel else { return }
        let want = !label.isHidden && SplitViewLayoutPolicy.shouldKeepUnscheduledBandNameClearOfPriorityIcon(
            idiom: UIDevice.current.userInterfaceIdiom,
            hingeAvailable: DeviceSizeManager.shared.hingeAvailable,
            isHingeClosed: DeviceSizeManager.shared.isHingeClosed
        )
        if let box = objc_getAssociatedObject(label, &WideBandNameColumnFlag.box) as? WideBandNameColumnBox {
            if want {
                applyWideBandNameColumn(box, to: label, in: cell)
            } else {
                parkWideBandNameColumn(box, on: label)
            }
            return
        }
        guard want, let icon = cell.viewWithTag(7) else { return }
        let leadingConstant = (label.frame.minX > 0.5 && label.frame.minX < 24)
            ? label.frame.minX
            : SplitViewLayoutPolicy.unscheduledBandNameNibLeading
        let leading = label.leadingAnchor.constraint(
            equalTo: cell.contentView.leadingAnchor,
            constant: leadingConstant
        )
        let trailing = label.trailingAnchor.constraint(
            equalTo: icon.leadingAnchor,
            constant: -SplitViewLayoutPolicy.closedDuoBandNameToPriorityIconGap
        )
        // Below the required width cap, so a measured column always wins and a
        // long name cannot paint through the icon.
        trailing.priority = UILayoutPriority(999)
        let maximumWidth = label.widthAnchor.constraint(lessThanOrEqualToConstant: 10000)
        let box = WideBandNameColumnBox(
            leading: leading,
            trailing: trailing,
            maximumWidth: maximumWidth
        )
        objc_setAssociatedObject(label, &WideBandNameColumnFlag.box, box, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        applyWideBandNameColumn(box, to: label, in: cell)
    }

    private func applyWideBandNameColumn(
        _ box: WideBandNameColumnBox,
        to label: UILabel,
        in cell: UITableViewCell
    ) {
        let measure = SplitViewLayoutPolicy.shouldMeasureUnscheduledBandName(
            idiom: UIDevice.current.userInterfaceIdiom,
            hingeAvailable: DeviceSizeManager.shared.hingeAvailable
        )
        NSLayoutConstraint.activate([box.leading, box.trailing])
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.clipsToBounds = true
        label.baselineAdjustment = .alignCenters
        label.allowsDefaultTighteningForTruncation = true
        guard measure else {
            box.maximumWidth.isActive = false
            box.trailing.priority = .required
            label.setContentCompressionResistancePriority(UILayoutPriority(200), for: .horizontal)
            label.setContentHuggingPriority(UILayoutPriority(200), for: .horizontal)
            label.font = UIFont.boldSystemFont(ofSize: SplitViewLayoutPolicy.unscheduledBandNamePointSize)
            label.preferredMaxLayoutWidth = 0
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = SplitViewLayoutPolicy.unscheduledBandNameMinimumScaleFactor
            return
        }
        let available = wideNameAvailableWidth(in: cell, labelLeading: box.leading.constant)
        if let available, available > 40 {
            box.maximumWidth.constant = available
            box.maximumWidth.isActive = true
        }
        box.trailing.priority = UILayoutPriority(999)
        label.setContentCompressionResistancePriority(.fittingSizeLevel, for: .horizontal)
        label.setContentHuggingPriority(.fittingSizeLevel, for: .horizontal)
        label.adjustsFontSizeToFitWidth = false
        label.minimumScaleFactor = 0
        guard let available, available > 40 else { return }
        let fit = SplitViewLayoutPolicy.wideUnscheduledBandNameDrawFit(
            text: label.text ?? "",
            availableWidth: available
        )
        label.font = UIFont.boldSystemFont(ofSize: fit.pointSize)
        label.preferredMaxLayoutWidth = available
    }

    /// Space for the name before the priority icon. Uses the icon's laid-out
    /// frame when this cell already has its column width; otherwise the
    /// storyboard pin (icon against the trailing margin).
    private func wideNameAvailableWidth(in cell: UITableViewCell, labelLeading: CGFloat) -> CGFloat? {
        let contentWidth = cell.contentView.bounds.width
        guard contentWidth > 1 else { return nil }
        if let icon = cell.viewWithTag(7) {
            let iconLeading = icon.frame.minX
            let laidOut = iconLeading > labelLeading + 40 && iconLeading <= contentWidth - 20
            if laidOut {
                return iconLeading - SplitViewLayoutPolicy.closedDuoBandNameToPriorityIconGap - labelLeading
            }
        }
        return SplitViewLayoutPolicy.wideUnscheduledBandNameColumnWidth(
            contentWidth: contentWidth,
            layoutMarginRight: cell.contentView.layoutMargins.right,
            labelLeading: labelLeading
        )
    }

    /// Schedule rows and the closed cover turn the wide column off. The
    /// constraints stay installed so the next band-list row can turn them on.
    private func parkWideBandNameColumn(_ box: WideBandNameColumnBox, on label: UILabel) {
        NSLayoutConstraint.deactivate([box.leading, box.trailing, box.maximumWidth])
        label.font = UIFont.boldSystemFont(ofSize: SplitViewLayoutPolicy.unscheduledBandNamePointSize)
        // Closed Duo installs its own column and sets compression itself.
        // Leave the 25pt face in place so that column scales from the storyboard size.
        guard objc_getAssociatedObject(label, &ClosedDuoBandNameFitFlag.column) == nil else { return }
        label.preferredMaxLayoutWidth = 100
        label.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.adjustsFontSizeToFitWidth = false
        label.minimumScaleFactor = 0
        label.baselineAdjustment = .alignBaselines
        label.allowsDefaultTighteningForTruncation = false
    }

    private func insetDayColumn(of cell: UITableViewCell, trailing: CGFloat) {
        guard let dayLabel = cell.viewWithTag(9) else { return }
        for constraint in cell.contentView.constraints {
            let pinsDayToContentTrailing =
                (constraint.firstItem === cell.contentView && constraint.firstAttribute == .trailing
                    && constraint.secondItem === dayLabel && constraint.secondAttribute == .trailing)
                || (constraint.firstItem === dayLabel && constraint.firstAttribute == .trailing
                    && constraint.secondItem === cell.contentView && constraint.secondAttribute == .trailing)
            if pinsDayToContentTrailing {
                // contentView.trailing = dayLabel.trailing + constant
                if constraint.firstItem === cell.contentView {
                    constraint.constant = trailing
                } else {
                    constraint.constant = -trailing
                }
            }
        }
    }
    
    /// Configure cell using pre-computed cached data (NO database calls during scrolling!)
    /// - Parameters:
    ///   - cell: The cell to configure
    ///   - cachedData: The pre-computed cell data
    ///   - bands: The bands array (for separator logic)
    ///   - indexPath: The index path (for separator logic)
    private func configureCellFromCache(
        _ cell: UITableViewCell,
        with cachedData: CellDataModel,
        bands: [String],
        indexPath: IndexPath
    ) {
        // Get UI elements by tags
        let indexForCell = cell.viewWithTag(1) as! UILabel
        let bandNameView = cell.viewWithTag(2) as! UILabel
        let locationView = cell.viewWithTag(3) as! UILabel
        let eventTypeImageView = cell.viewWithTag(4) as! UIImageView
        let rankImageView = cell.viewWithTag(5) as! UIImageView
        let attendedView = cell.viewWithTag(6) as! UIImageView
        let rankImageViewNoSchedule = cell.viewWithTag(7) as! UIImageView
        let startTimeView = cell.viewWithTag(14) as! UILabel
        let endTimeView = cell.viewWithTag(8) as! UILabel
        let dayLabelView = cell.viewWithTag(9) as! UILabel
        let dayView = cell.viewWithTag(10) as! UILabel
        let bandNameNoSchedule = cell.viewWithTag(12) as! UILabel
        
        // Configure cell colors
        cell.backgroundColor = UIColor.black
        cell.textLabel?.textColor = UIColor.white
        
        // CRITICAL FIX: Set indexText for swipe action parsing
        // The swipe action reads cell.textLabel?.text and expects format: "bandName;location;event;startTime"
        cell.textLabel?.text = cachedData.indexText
        
        // Configure text colors (from cached data)
        bandNameView.textColor = cachedData.bandNameColor
        // Don't set locationView.textColor here - it will be set via attributed string foregroundColor
        startTimeView.textColor = UIColor.white
        endTimeView.textColor = hexStringToUIColor(hex: "#797D7F")
        dayView.textColor = UIColor.white
        bandNameNoSchedule.textColor = UIColor.white
        
        // Set text from cached data with venue colors
        // For bandNameView: Create attributed string with venue color marker if has schedule
        if cachedData.hasSchedule {
            if cachedData.isPartialInfo {
                // Partial info: "   " + location (colored marker on 2nd space)
                let locationString = "   " + cachedData.location
                let venueString = NSMutableAttributedString(string: locationString)
                // Second space - colored marker with fixed 17pt font
                venueString.addAttribute(NSAttributedString.Key.font, value: UIFont.boldSystemFont(ofSize: 17), range: NSRange(location: 1, length: 1))
                venueString.addAttribute(NSAttributedString.Key.backgroundColor, value: cachedData.venueBackgroundColor, range: NSRange(location: 1, length: 1))
                // Location text (after the three spaces) - variable size font
                if cachedData.location.count > 0 {
                    let locationTextSize = calculateOptimalFontSize(for: cachedData.location, in: bandNameView, markerWidth: 17, maxSize: 16, minSize: 12)
                    venueString.addAttribute(NSAttributedString.Key.font, value: UIFont.systemFont(ofSize: locationTextSize), range: NSRange(location: 3, length: cachedData.location.count))
                    venueString.addAttribute(NSAttributedString.Key.foregroundColor, value: UIColor.lightGray, range: NSRange(location: 3, length: cachedData.location.count))
                }
                bandNameView.adjustsFontSizeToFitWidth = false
                bandNameView.backgroundColor = UIColor.clear
                bandNameView.attributedText = venueString
                
                // Also set locationView with venue color for partial info
                var locationOfVenue = "  " + (venueLocation[cachedData.location] ?? "")
                if !cachedData.notes.isEmpty && cachedData.notes != " " {
                    locationOfVenue += " " + cachedData.notes
                }
                let locationOfVenueString = NSMutableAttributedString(string: locationOfVenue)
                // First space - colored marker with fixed 17pt font
                locationOfVenueString.addAttribute(NSAttributedString.Key.font, value: UIFont.boldSystemFont(ofSize: 17), range: NSRange(location: 0, length: 1))
                locationOfVenueString.addAttribute(NSAttributedString.Key.backgroundColor, value: cachedData.venueBackgroundColor, range: NSRange(location: 0, length: 1))
                // Venue text (after the two spaces) - variable size font
                if locationOfVenue.count > 2 {
                    let venueText = String(locationOfVenue.dropFirst(2))
                    let venueTextSize = calculateOptimalFontSize(for: venueText, in: locationView, markerWidth: 17, maxSize: 16, minSize: 12)
                    locationOfVenueString.addAttribute(NSAttributedString.Key.font, value: UIFont.systemFont(ofSize: venueTextSize), range: NSRange(location: 2, length: locationOfVenue.count - 2))
                    locationOfVenueString.addAttribute(NSAttributedString.Key.foregroundColor, value: UIColor.lightGray, range: NSRange(location: 2, length: locationOfVenue.count - 2))
                }
                locationView.adjustsFontSizeToFitWidth = false
                locationView.backgroundColor = UIColor.clear
                locationView.attributedText = locationOfVenueString
            } else {
                // Full info: "  " + locationText (colored marker on 1st space)
                let locationString = "  " + cachedData.locationText
                let myMutableString = NSMutableAttributedString(string: locationString)
                // First space - colored marker with fixed 17pt font
                myMutableString.addAttribute(NSAttributedString.Key.font, value: UIFont.boldSystemFont(ofSize: 17), range: NSRange(location: 0, length: 1))
                myMutableString.addAttribute(NSAttributedString.Key.backgroundColor, value: cachedData.venueBackgroundColor, range: NSRange(location: 0, length: 1))
                // Location text (after the two spaces) - variable size font
                if cachedData.locationText.count > 0 {
                    let locationTextSize = calculateOptimalFontSize(for: cachedData.locationText, in: locationView, markerWidth: 17, maxSize: 16, minSize: 12)
                    myMutableString.addAttribute(NSAttributedString.Key.font, value: UIFont.systemFont(ofSize: locationTextSize), range: NSRange(location: 2, length: cachedData.locationText.count))
                    myMutableString.addAttribute(NSAttributedString.Key.foregroundColor, value: UIColor.lightGray, range: NSRange(location: 2, length: cachedData.locationText.count))
                }
                locationView.adjustsFontSizeToFitWidth = false
                locationView.backgroundColor = UIColor.clear
                locationView.attributedText = myMutableString
                bandNameView.text = cachedData.bandName
            }
        } else {
            // No schedule - just plain text
            bandNameView.text = cachedData.bandName
            locationView.text = cachedData.locationText
        }
        
        startTimeView.text = cachedData.startTimeText
        endTimeView.text = cachedData.endTimeText
        // Red-circle Day column: `UILabel` tag 10 — value is `cachedData.dayText` only; optional `d/m` swap from that text + region.
        dayView.text = dayListLabelTextForRegion(cachedData.dayText)
        dayLabelView.text = NSLocalizedString("Day", comment: "Day label in list")
        bandNameNoSchedule.text = cachedData.bandName
        
        // Set images from cached data
        eventTypeImageView.image = cachedData.eventIcon
        rankImageView.image = cachedData.priorityIcon
        attendedView.image = cachedData.attendedIcon
        rankImageViewNoSchedule.image = cachedData.priorityIcon
        
        // Configure visibility based on cached data
        if cachedData.hasSchedule {
            // Has schedule - show schedule elements
            locationView.isHidden = false
            startTimeView.isHidden = false
            endTimeView.isHidden = false
            dayView.isHidden = false
            dayLabelView.isHidden = false
            attendedView.isHidden = false
            eventTypeImageView.isHidden = false
            rankImageView.isHidden = false
            bandNameView.isHidden = false
            rankImageViewNoSchedule.isHidden = true
            bandNameNoSchedule.isHidden = true
            indexForCell.isHidden = true
        } else {
            // No schedule - show band name only elements
            locationView.isHidden = true
            startTimeView.isHidden = true
            endTimeView.isHidden = true
            dayView.isHidden = true
            dayLabelView.isHidden = true
            attendedView.isHidden = true
            eventTypeImageView.isHidden = true
            rankImageView.isHidden = true
            bandNameView.isHidden = true
            rankImageViewNoSchedule.isHidden = false
            bandNameNoSchedule.isHidden = false
            indexForCell.isHidden = true
        }
        
        applyUsableWidthInsets(to: cell, hideSeparator: cachedData.shouldHideSeparator)
    }
    
    // MARK: - Table View Helpers
    
    /// Gets the band name for a given row number
    /// - Parameters:
    ///   - rowNumber: The row number
    ///   - bands: The bands array
    /// - Returns: The band name string, or empty string if invalid
    func currentlySectionBandName(_ rowNumber: Int, bands: [String]) -> String {
        print("bands type in currentlySectionBandName:", type(of: bands))
        var bandName = ""
    
        print ("SelfBandCount is " + String(bands.count) + " rowNumber is " + String(rowNumber))
        
        // Add safety check for empty bands array during data refresh
        guard !bands.isEmpty else {
            print("ERROR: Bands array is empty in currentlySectionBandName - this may happen during data refresh")
            return ""
        }
        
        if (bands.count > rowNumber && rowNumber >= 0){
            bandName = bands[rowNumber]
        } else {
            print("ERROR: Invalid rowNumber \(rowNumber) for bands array (count: \(bands.count))")
        }
        
        return bandName
    }
    
    /// Festival day label (e.g. "Day 2") for a list row — matches filtered list display, not unfiltered time-slot data.
    private func scheduleDayForListRow(_ row: Int, bands: [String]) -> String? {
        guard row >= 0, row < bands.count else { return nil }
        if let cached = CellDataCache.shared.getCellData(at: row), !cached.scheduleDayRaw.isEmpty {
            return cached.scheduleDayRaw
        }
        let bandEntry = bands[row]
        guard let timeIndexString = bandEntry.components(separatedBy: ":").first,
              let timeIndex = Double(timeIndexString) else {
            return nil
        }
        let bandName = getNameFromSortable(bandEntry, sortedBy: getSortedBy())
        let day = schedule.getData(bandName, index: timeIndex, variable: dayField)
        return day.isEmpty ? nil : day
    }
    
    /// Updates the current viewing day from visible cells in the table view
    /// Uses the topmost visible scheduled entry (same row the user sees at the top of the list).
    func updateCurrentViewingDayFromVisibleCells(
        tableView: UITableView,
        bands: [String],
        currentViewingDay: inout String?
    ) {
        let topPoint = CGPoint(x: tableView.bounds.midX, y: tableView.contentOffset.y + tableView.contentInset.top)
        var topmostRow: Int?
        
        if let indexPath = tableView.indexPathForRow(at: topPoint) {
            topmostRow = indexPath.row
        } else if let visibleIndexPaths = tableView.indexPathsForVisibleRows, !visibleIndexPaths.isEmpty {
            topmostRow = visibleIndexPaths.map(\.row).min()
        }
        
        guard let startRow = topmostRow, startRow < bands.count else {
            print("⚠️ [LANDSCAPE_SCHEDULE] Could not determine topmost visible row")
            return
        }
        
        let maxRowsToCheck = min(20, bands.count - startRow)
        for offset in 0..<maxRowsToCheck {
            let row = startRow + offset
            if let day = scheduleDayForListRow(row, bands: bands) {
                currentViewingDay = day
                print("✅ [LANDSCAPE_SCHEDULE] Viewing day from topmost list row \(row): '\(day)'")
                return
            }
        }
        
        print("⚠️ [LANDSCAPE_SCHEDULE] No scheduled day found from row \(startRow) (checked \(maxRowsToCheck) rows)")
    }
    
    /// Returns the first table view row index that belongs to the given day (e.g. "Day 3").
    /// Used when switching from calendar to list so the list can scroll to the same day.
    /// - Parameters:
    ///   - day: Day label to find (e.g. "Day 1", "Day 3")
    ///   - bands: The bands array (sortable entries with optional "timeIndex:bandName" format)
    /// - Returns: Row index of the first event on that day, or nil if not found
    func firstRowIndex(forDay day: String, bands: [String]) -> Int? {
        for row in bands.indices {
            if scheduleDayForListRow(row, bands: bands) == day {
                return row
            }
        }
        return nil
    }
    
    /// Gets the number of rows for the table view
    /// - Parameter bands: The bands array
    /// - Returns: The number of rows
    func numberOfRows(bands: [String]) -> Int {
        let timestamp = CFAbsoluteTimeGetCurrent()
        print("📊 [TABLE_VIEW] numberOfRowsInSection CALLED at \(timestamp)")
        print("📊 [TABLE_VIEW] Current thread: \(Thread.current.isMainThread ? "MAIN" : "BACKGROUND")")
        print("📊 [TABLE_VIEW] bands.count = \(bands.count)")
        print("bands type:", type(of: bands))
        
        // Add safety check for empty bands array during data refresh
        if bands.isEmpty {
            print("⚠️ Bands array is empty in numberOfRowsInSection - this may happen during data refresh")
            return 0
        }
        
        print("📊 [TABLE_VIEW] Returning \(bands.count) rows")
        return bands.count
    }
    
    /// Handles willDisplay cell callback to track viewing day
    /// - Parameters:
    ///   - cell: The cell being displayed
    ///   - indexPath: The index path
    ///   - bands: The bands array
    ///   - showScheduleView: Whether schedule view is enabled
    ///   - currentViewingDay: Reference to the current viewing day variable to update
    func willDisplayCell(
        cell: UITableViewCell,
        forRowAt indexPath: IndexPath,
        bands: [String],
        showScheduleView: Bool,
        currentViewingDay: inout String?
    ) {
        // Day tracking is done from the topmost visible row (see updateCurrentViewingDayFromVisibleCells).
        // Do not update here — willDisplay fires for every cell entering the viewport (often the bottom).
        // The cell has its final width here, so the closed-Duo name column can be
        // measured against the priority icon after layout.
        fitClosedDuoUnscheduledBandName(of: cell)
        alignBandListPriorityIconWithName(of: cell)
        fitWideBandListNameColumn(of: cell)
    }
    
    // MARK: - UI Updates
    
    /// Sets the filter title text based on active filters
    /// - Parameters:
    ///   - bands: The bands array (for early initialization check)
    ///   - listCount: The current list count
    ///   - searchText: The current search text
    ///   - filterTextNeeded: Reference to filterTextNeeded variable to update
    ///   - filtersOnText: Reference to filtersOnText variable to update
    ///   - hiddenRecordsCount: Rows hidden vs lineup/event total (same basis as orange badge); "(Filtering)" only when > 0
    func setFilterTitleText(
        bands: [String],
        listCount: Int,
        searchText: String?,
        filterTextNeeded: inout Bool,
        filtersOnText: inout String,
        hiddenRecordsCount: Int
    ) {
        print("🔧 [INIT_DEBUG] setFilterTitleText() ENTERED")
        
        // FIXED: Determine if filters are active by checking actual filter settings, not counts
        print("🔍 [FILTER_STATUS] Checking filter status...")
        
        // Check if ANY filters are active (non-default state)
        // DEFAULT STATE: All filters ON except attendance filter OFF
        let priorityFiltersActive = !(getMustSeeOn() == true && getMightSeeOn() == true && getWontSeeOn() == true && getUnknownSeeOn() == true)
        // Use persisted venue filter state: any venue (configured or discovered) with show: false means venue filters are active
        let allVenueStates = getAllVenueFilterStates()
        let venueFiltersActive = allVenueStates.values.contains(false)
        if !allVenueStates.isEmpty {
            let hiddenCount = allVenueStates.values.filter { !$0 }.count
            print("🔍 [FILTER_STATUS] Venue filter states: \(allVenueStates.count) total, \(hiddenCount) hidden")
        }
        let eventTypeFiltersActive = !(getShowSpecialEvents() == true && getShowUnofficalEvents() == true && getShowMeetAndGreetEvents() == true)
        let attendanceFilterActive = getShowOnlyWillAttened() == true  // Default is false, so true means active
        let searchActive = searchText?.isEmpty == false
        
        print("🔍 [FILTER_STATUS] ===== FILTER DETECTION =====")
        print("🔍 [FILTER_STATUS] Priority filters - Must:\(getMustSeeOn()), Might:\(getMightSeeOn()), Wont:\(getWontSeeOn()), Unknown:\(getUnknownSeeOn())")
        print("🔍 [FILTER_STATUS] Priority filters active: \(priorityFiltersActive)")
        print("🔍 [FILTER_STATUS] Venue filters active: \(venueFiltersActive)")  
        print("🔍 [FILTER_STATUS] Event type filters active: \(eventTypeFiltersActive)")
        print("🔍 [FILTER_STATUS] Unofficial events: \(getShowUnofficalEvents())")
        print("🔍 [FILTER_STATUS] Attendance filter active: \(attendanceFilterActive)")
        print("🔍 [FILTER_STATUS] Search active: \(searchActive)")
        
        // Enable Clear Filters if ANY filter is active (non-default)
        let anyFiltersActive = priorityFiltersActive || venueFiltersActive || eventTypeFiltersActive || attendanceFilterActive || searchActive
        filterTextNeeded = anyFiltersActive  // CORRECTED: Clear Filters enabled when filters are active
        
        print("🔍 [FILTER_STATUS] anyFiltersActive: \(anyFiltersActive)")
        print("🔍 [FILTER_STATUS] filterTextNeeded: \(filterTextNeeded)")
        print("🔍 [FILTER_STATUS] Summary: Clear All Filters should be \(filterTextNeeded ? "ENABLED" : "DISABLED")")
        
        print("🔍 [FILTER_STATUS] Final filterTextNeeded: \(filterTextNeeded)")
        
        // Nav title no longer appends "(Filtering)"; the Filters badge is the indicator.
        filtersOnText = ""
        
        print("🔍 [FILTER_STATUS] filtersOnText set to: '\(filtersOnText)' (hiddenRecordsCount=\(hiddenRecordsCount))")
    }
    
    // MARK: - Icon Helpers
    
    /// Sets an icon with background color for a cell
    /// - Parameters:
    ///   - iconImage: The icon image
    ///   - backColor: The background color
    ///   - cellHeight: The cell height
    ///   - cellWidth: The cell width
    ///   - backgroundColor: Reference to backgroundColor variable to update
    func setIcon(
        iconImage: UIImage,
        backColor: UIColor,
        cellHeight: CGFloat,
        cellWidth: CGFloat,
        backgroundColor: inout UIColor
    ) {
        let cellFrame = CGRect(origin: .zero, size: CGSize(width: cellWidth*0.5, height: cellHeight))
        let imageFrame = CGRect(x:0, y:0,width:iconImage.size.width, height: iconImage.size.height)
        let insetFrame = cellFrame.insetBy(dx: ((cellFrame.size.width - imageFrame.size.width) / 2), dy: ((cellFrame.size.height - imageFrame.size.height) / 2))
        let targetFrame = insetFrame.offsetBy(dx: -(insetFrame.width / 2.0), dy: 0.0)
        let imageView = UIImageView(frame: imageFrame)
        imageView.image = iconImage
        imageView.contentMode = .left
        guard let resizedImage = imageView.image else { return }
        UIGraphicsBeginImageContextWithOptions(CGSize(width: cellWidth, height: cellHeight), false, 0)
        guard let context = UIGraphicsGetCurrentContext() else { return }
        backColor.setFill()
        context.fill(CGRect(x:0, y:0, width:cellWidth, height:cellHeight))
        resizedImage.draw(in: CGRect(x:(targetFrame.origin.x / 2), y: targetFrame.origin.y, width:targetFrame.width, height:targetFrame.height))
        guard let actionImage = UIGraphicsGetImageFromCurrentImageContext() else { return }
        UIGraphicsEndImageContext()
        backgroundColor = UIColor.init(patternImage: actionImage)
    }
}
