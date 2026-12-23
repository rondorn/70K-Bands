//
//  localNotificationHandler.swift
//  70K Bands
//
//  Created by Ron Dorn on 2/6/15.
//  Copyright (c) 2015 Ron Dorn. All rights reserved.
//

import Foundation
import UIKit
import UserNotifications

/// Rebuilds local UNUserNotificationCenter show-time alerts (Must/Might/Wont timers).
/// Does not handle FCM push announcements.
final class LocalNotificationRebuildCoordinator {
    static let shared = LocalNotificationRebuildCoordinator()

    private let coordinatorQueue = DispatchQueue(label: "com.70kbands.notification.rebuild")
    private var pendingWorkItem: DispatchWorkItem?
    private var rebuildInProgress = false
    private var rerunRequested = false
    private var lastForegroundRecoveryTrigger: Date?
    private let foregroundRecoveryDebounceSeconds: TimeInterval = 2.0

    private init() {}

    /// Schedule alerts changed — rebuild on next background (not immediately while using the app).
    func markLocalAlertsPending(reason: String) {
        BackgroundWorkMonitor.shared.markLocalAlertsPending(context: reason)
        print("🔔 [LOCAL_ALERTS] deferred reason='\(reason)'")
    }

    /// After CSV/schedule refresh: schedule is authoritative — rebuild as soon as gates allow.
    func rebuildWhenScheduleReady(reason: String) {
        BackgroundWorkMonitor.shared.markLocalAlertsPending(context: reason)
        print("🔔 [LOCAL_ALERTS] schedule ready — will rebuild when gates allow reason='\(reason)'")
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.tryRebuildIfPending(reason: reason)
        }
    }

    /// Foreground/background recovery entry — rebuild if work is pending and schedule is ready.
    func tryRebuildIfPending(reason: String) {
        guard BackgroundWorkMonitor.shared.hasPendingLocalAlerts() else { return }
        runForegroundRebuildIfNeeded(reason: reason)
    }

    static func rebuildReadinessSnapshot() -> String {
        if MasterViewController.isYearChangeInProgress { return "yearChangeInProgress" }
        if MasterViewController.isCsvDownloadInProgress { return "csvDownloadInProgress" }
        if scheduleHandler.shared.schedulingData.isEmpty { return "schedulingDataEmpty" }
        let currentYearFromPointer = getCachedPointerEventYear()
        if eventYear > 0, currentYearFromPointer > 0, eventYear != currentYearFromPointer {
            return "nonCurrentYear(eventYear=\(eventYear),pointer=\(currentYearFromPointer))"
        }
        return "ready"
    }

    static func canRebuildLocalAlertsNow() -> Bool {
        rebuildReadinessSnapshot() == "ready"
    }

    /// Home button / lock — start rebuild while the app still has CPU.
    func startLocalAlertsEarlyIfNeeded() {
        BackgroundWorkMonitor.shared.markLocalAlertsPending(context: "resign-active")
        runForegroundRebuildIfNeeded(reason: "resign-active")
    }

    /// True wake: rebuild from the latest ranks, attendance, and schedule.
    func recoverLocalAlertsOnForeground() {
        if let lastTrigger = lastForegroundRecoveryTrigger,
           Date().timeIntervalSince(lastTrigger) < foregroundRecoveryDebounceSeconds {
            return
        }
        lastForegroundRecoveryTrigger = Date()
        BackgroundWorkMonitor.shared.markLocalAlertsPending(context: "foreground-recovery")
        runForegroundRebuildIfNeeded(reason: "foreground-recovery")
    }

    private func runForegroundRebuildIfNeeded(reason: String) {
        guard Self.canRebuildLocalAlertsNow() else {
            print("🔔 [LOCAL_ALERTS] foreground rebuild skipped — \(Self.rebuildReadinessSnapshot()) (\(reason))")
            return
        }
        if rebuildInProgress {
            print("🔔 [LOCAL_ALERTS] rebuild already in flight for \(reason); coalescing")
            rerunRequested = true
            return
        }
        print("🔔 [LOCAL_ALERTS] foreground rebuild starting reason='\(reason)'")
        performRebuild(reason: reason, completion: nil)
    }

    /// Called from AppDelegate when entering background.
    func runBackgroundRebuildIfNeeded(application: UIApplication, reason: String) {
        BackgroundWorkMonitor.shared.markLocalAlertsPending(context: reason)
        guard Self.canRebuildLocalAlertsNow() else {
            print("🔔 [LOCAL_ALERTS] skip background rebuild — \(Self.rebuildReadinessSnapshot())")
            scheduleBackgroundRebuildRetry(application: application, reason: reason)
            return
        }

        var backgroundTask: UIBackgroundTaskIdentifier = .invalid
        backgroundTask = application.beginBackgroundTask(withName: "LocalAlertRebuild") { [weak self] in
            print("⚠️ Local alert rebuild background task expiring")
            BackgroundWorkMonitor.shared.markLocalAlertsPending(context: "bg-task-expired")
            self?.coordinatorQueue.async {
                self?.rebuildInProgress = false
            }
            if backgroundTask != .invalid {
                application.endBackgroundTask(backgroundTask)
                backgroundTask = .invalid
            }
        }

        coordinatorQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingWorkItem?.cancel()
            self.performRebuild(reason: reason) {
                if backgroundTask != .invalid {
                    application.endBackgroundTask(backgroundTask)
                }
            }
        }
        print("🔔 [LOCAL_ALERTS] background rebuild queued reason='\(reason)'")
    }

    private func performRebuild(reason: String, completion: (() -> Void)? = nil) {
        if rebuildInProgress {
            rerunRequested = true
            print("🔔 [LOCAL_ALERTS] rebuild already in progress; rerun requested reason='\(reason)'")
            completion?()
            return
        }

        guard Self.canRebuildLocalAlertsNow() else {
            print("🔔 [LOCAL_ALERTS] rebuild skipped — \(Self.rebuildReadinessSnapshot()) reason='\(reason)'")
            completion?()
            return
        }

        rebuildInProgress = true
        print("🔔 [LOCAL_ALERTS] starting reason='\(reason)'")

        DispatchQueue.global(qos: .userInitiated).async {
            let localNotification = localNoticationHandler()
            let finished = localNotification.syncLocalShowAlerts()

            self.coordinatorQueue.async {
                self.rebuildInProgress = false
                if finished {
                    BackgroundWorkMonitor.shared.clearLocalAlertsPending()
                    print("🔔 [LOCAL_ALERTS] completed reason='\(reason)'")
                } else {
                    BackgroundWorkMonitor.shared.markLocalAlertsPending(context: "rebuild-incomplete")
                    print("🔔 [LOCAL_ALERTS] incomplete reason='\(reason)' — pending kept for wake recovery")
                }
                completion?()

                if self.rerunRequested {
                    self.rerunRequested = false
                    print("🔔 [LOCAL_ALERTS] coalesced rerun")
                    self.performRebuild(reason: "coalesced-rerun", completion: nil)
                }
            }
        }
    }

    /// CSV/import flags may still be set when iOS backgrounds us — retry once after a short delay.
    private func scheduleBackgroundRebuildRetry(application: UIApplication, reason: String) {
        coordinatorQueue.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self else { return }
            guard BackgroundWorkMonitor.shared.hasPendingLocalAlerts() else { return }
            guard Self.canRebuildLocalAlertsNow() else {
                print("🔔 [LOCAL_ALERTS] background retry still blocked — \(Self.rebuildReadinessSnapshot())")
                return
            }
            print("🔔 [LOCAL_ALERTS] background retry proceeding reason='\(reason)'")
            self.runBackgroundRebuildIfNeeded(application: application, reason: "\(reason)-retry")
        }
    }
}

class localNoticationHandler {
    
    var schedule = scheduleHandler.shared
    var alertTextMessage = String()
    let attendedHandle = ShowsAttended()
    var dataHandle = dataHandler()
    
    /**
     Initializes a new instance of localNoticationHandler.
     */
    init(){

    }

    /**
     Refreshes alerts by marking them pending for the next background rebuild.
     */
    func refreshAlerts(){
        if #available(iOS 10.0, *) {
            LocalNotificationRebuildCoordinator.shared.markLocalAlertsPending(reason: "localNotificationHandler.refreshAlerts")
        } else {
            // Fallback on earlier versions
        }
    }
    
    // Cache for alert checking operations
    private var cachedActiveProfile: String?
    private var cachedPriorities: [String: Int] = [:]
    private var cachedAttendances: [String: String] = [:]
    
    /**
     Clears the alert checking cache. Call this when preferences change or data is refreshed.
     */
    func clearAlertCache() {
        cachedActiveProfile = nil
        cachedPriorities.removeAll()
        cachedAttendances.removeAll()
    }
    
    /**
     Determines if an event should be added to notifications based on band, event type, and user preferences.
     - Parameters:
        - bandName: The name of the band.
        - eventType: The type of event.
        - startTime: The start time of the event.
        - location: The location of the event.
     - Returns: true if the event should be added to notifications, false otherwise.
     */
    func willAddToNotifications(_ bandName: String, eventType :String, startTime: String, location:String) -> Bool{
        var alertStatus = false
        
        // Alerts always use Default, even while a shared profile is on screen.
        if cachedActiveProfile == nil {
            cachedActiveProfile = "Default"
        }
        
        // Build attendance index for caching
        let attendanceIndex = bandName + ":" + location + ":" + startTime + ":" + eventType + ":" + String(eventYear)
        
        // Get attendance status with caching
        let attendedStatus: String
        if let cached = cachedAttendances[attendanceIndex] {
            attendedStatus = cached
        } else {
            attendedStatus = attendedHandle.getShowAttendedStatus(band: bandName, location: location, startTime: startTime, eventType: eventType, eventYearString: String(eventYear), profileName: "Default")
            cachedAttendances[attendanceIndex] = attendedStatus
        }
        
        if (getOnlyAlertForAttendedValue() == true){
            if (attendedStatus != sawNoneStatus){
                alertStatus = true
            }
        } else {
            if (eventType == specialEventType && getAlertForSpecialValue() == true){
                alertStatus = true
            }
            if (eventType == showType && getAlertForShowsValue() == true){
                alertStatus = checkBandPriority(bandName, attendedStatus:attendedStatus)
            }
            if (eventType == listeningPartyType && getAlertForListeningEvents() == true){
                alertStatus = checkBandPriority(bandName, attendedStatus:attendedStatus)
            }
            if (eventType == meetAndGreetype && getAlertForMandGValue() == true){
                alertStatus = checkBandPriority(bandName, attendedStatus:attendedStatus)
            }
            if (eventType == clinicType && getAlertForClinicEvents() == true){
                alertStatus = checkBandPriority(bandName, attendedStatus:attendedStatus)
            }
            if ((eventType == unofficalEventType || eventType == unofficalEventTypeOld) && getAlertForUnofficalEventsValue() == true){
                alertStatus = checkBandPriority(bandName, attendedStatus:attendedStatus)
            }
        }
        
        return alertStatus
    }
    
    /**
     Checks if a band should trigger an alert based on priority and attendance status.
     Uses cached priority lookups to avoid repeated database queries.
     - Parameters:
        - bandName: The name of the band.
        - attendedStatus: The attendance status for the band.
     - Returns: true if the band should trigger an alert, false otherwise.
     */
    func checkBandPriority (_ bandName: String, attendedStatus: String)->Bool{
        
        // Get priority with caching
        let priority: Int
        if let cached = cachedPriorities[bandName] {
            priority = cached
        } else {
            let priorityManager = SQLitePriorityManager.shared
            priority = priorityManager.getPriority(for: bandName, profileName: "Default")
            cachedPriorities[bandName] = priority
        }
        
        if (getMustSeeAlertValue() == true && priority == 1){
            return true
        }
        if (getMightSeeAlertValue()  == true && priority == 2){
            return true
        }
        
        if (getMustSeeAlertValue() == true && attendedStatus != sawNoneStatus){
            return true
        }
        
        return false
    }
    
    /**
     Sets the alert message for a given event name and date, based on event type.
     - Parameters:
        - name: The name of the event or band.
        - indexValue: The date of the event.
     */
    func getAlertMessage(_ name:String, indexValue: Date){
        
        let eventType = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: "Type")
        
        switch eventType {
            
        case showType:
            showMessage(name, indexValue: indexValue)
            
        case specialEventType:
            specialEventMessage(name, indexValue: indexValue)
            
        case meetAndGreetype:
            meetingAndGreetMessage(name, indexValue: indexValue)
            
        case clinicType:
            clinicMessage(name, indexValue: indexValue)
            
        case listeningPartyType:
            listeningPartyMessage (name, indexValue: indexValue)
        
        case unofficalEventType, unofficalEventTypeOld:
            unofficalEventMessage(name, indexValue: indexValue)
            
        default:
            print("Unknown type")
            
        }
    }
    
    /**
     Sets the alert message for a show event.
     - Parameters:
        - name: The name of the band.
        - indexValue: The date of the event.
     */
    func showMessage(_ name:String, indexValue: Date){
        
        let locationName = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: locationField)
        let startingTime = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: startTimeField)
        
        alertTextMessage = name + " will be playing the " + locationName + " at " + formatTimeValue(timeValue: startingTime)
    }
    
    /**
     Sets the alert message for a special event.
     - Parameters:
        - name: The name of the event.
        - indexValue: The date of the event.
     */
    func specialEventMessage(_ name:String, indexValue: Date){
        
        let locationName = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: locationField)
        let startingTime = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: startTimeField)
        
        alertTextMessage = "Special event '" + name + "' is taking place at the " + locationName + " starting at " + formatTimeValue(timeValue: startingTime)
    }

    /**
     Sets the alert message for an unofficial event.
     - Parameters:
        - name: The name of the event.
        - indexValue: The date of the event.
     */
    func unofficalEventMessage(_ name:String, indexValue: Date){
        
        let locationName = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: locationField)
        let startingTime = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: startTimeField)
        
        alertTextMessage = "Unoffical event '" + name + "' is taking place at " + locationName + " starting at " + formatTimeValue(timeValue: startingTime)
    }
    
    /**
     Sets the alert message for a meet and greet event.
     - Parameters:
        - name: The name of the band.
        - indexValue: The date of the event.
     */
    func meetingAndGreetMessage(_ name:String, indexValue: Date){
        
        let locationName = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: locationField)
        let startingTime = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: startTimeField)
        
        alertTextMessage = name + " is holding a Meet and Greet at the " + locationName + " starting at " + formatTimeValue(timeValue: startingTime)
    }
    
    /**
     Sets the alert message for a listening party event.
     - Parameters:
        - name: The name of the band.
        - indexValue: The date of the event.
     */
    func listeningPartyMessage(_ name:String, indexValue: Date){
        
        let locationName = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: locationField)
        let startingTime = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: startTimeField)
        
        alertTextMessage = name + " is holding a new album listening party at the " + locationName + " starting at " + formatTimeValue(timeValue: startingTime)
    }
    
    /**
     Sets the alert message for a clinic event.
     - Parameters:
        - name: The name of the band.
        - indexValue: The date of the event.
     */
    func clinicMessage(_ name:String, indexValue: Date){
        
        let locationName = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: locationField)
        let startingTime = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: startTimeField)
        let note = schedule.getData(name, index: indexValue.timeIntervalSinceReferenceDate, variable: notesField)
        
        alertTextMessage = note + " from " + name + " is holding a clinic at the " + locationName + " starting at " + formatTimeValue(timeValue: startingTime)
    }
    
    /// Five-day horizon for building local show alerts.
    static let localAlertScheduleWindow: TimeInterval = 5 * 24 * 60 * 60
    static let localShowAlertIdentifierPrefix = "localShowAlert|"
    private static let maxPendingLocalNotifications = 64

    /**
     Adds notifications for all eligible events in the schedule.
     TIMEZONE FIX: Recalculates event times using current timezone, not pre-calculated values.
     This ensures notifications fire at the correct local time even after timezone changes.
     */
    func addNotifications(){
        _ = syncLocalShowAlerts()
    }

    /// Builds the desired alert map, schedules or replaces those alerts, then prunes stale IDs.
    /// Never clears the full pending set first, so a background kill cannot wipe every alert.
    @discardableResult
    func syncLocalShowAlerts() -> Bool {
        print ("✅ [THREAD_SAFE] syncLocalShowAlerts: No locking needed with SQLite")
        clearAlertCache()

        if MasterViewController.isYearChangeInProgress {
            print("🚫 [YEAR_CHANGE] syncLocalShowAlerts: Skipping - year change in progress")
            return false
        }
        if MasterViewController.isCsvDownloadInProgress {
            print("🚫 [YEAR_CHANGE] syncLocalShowAlerts: Skipping - CSV download in progress")
            return false
        }

        let currentYearFromPointer = getCachedPointerEventYear()
        if eventYear > 0, currentYearFromPointer > 0, eventYear != currentYearFromPointer {
            print("🚫 [ALERTS] syncLocalShowAlerts: Skipping - non-current year selected (eventYear=\(eventYear), current=\(currentYearFromPointer))")
            return false
        }

        if schedule.schedulingData.isEmpty {
            print("[YEAR_CHANGE_DEBUG] syncLocalShowAlerts: Skipping - schedule data is empty")
            return false
        }

        let desired = buildDesiredLocalShowAlerts()
        return applyDesiredLocalShowAlerts(desired)
    }

    private struct DesiredLocalShowAlert {
        let identifier: String
        let message: String
        let fireDate: Date
    }

    private func eventStartIsWithinAlertWindow(_ start: Date, now: Date = Date()) -> Bool {
        let delta = start.timeIntervalSince(now)
        return delta >= 0 && delta <= Self.localAlertScheduleWindow
    }

    private func localShowAlertIdentifier(bandName: String, date: String, eventType: String, location: String, startTime: String) -> String {
        return Self.localShowAlertIdentifierPrefix + [bandName, date, eventType, location, startTime, String(eventYear)].joined(separator: "|")
    }

    private func buildDesiredLocalShowAlerts() -> [DesiredLocalShowAlert] {
        var eventsScanned = 0
        var eventsEligible = 0
        var skippedPast = 0
        var skippedOutsideWindow = 0
        var parseFallbackUsed = 0
        var desired: [DesiredLocalShowAlert] = []
        var seenIdentifiers = Set<String>()
        let now = Date()
        let bandCount = schedule.schedulingData.count
        print("🔔 [LOCAL_ALERTS] syncLocalShowAlerts scanning \(bandCount) bands")

        var anyEventInWindow = false
        for bandName in schedule.schedulingData {
            guard let bandSchedule = schedule.schedulingData[bandName.0] else { continue }
            for startTime in bandSchedule {
                guard let eventData = bandSchedule[startTime.0],
                      let startTimeValue = eventData[startTimeField],
                      let dateValue = eventData[dateField] else { continue }
                var recalculatedTimeIndex = calculateTimeIndexForAlert(date: dateValue, time: startTimeValue)
                if recalculatedTimeIndex == -1 {
                    recalculatedTimeIndex = startTime.0
                }
                if recalculatedTimeIndex == -1 { continue }
                let startDate = Date(timeIntervalSinceReferenceDate: recalculatedTimeIndex)
                if eventStartIsWithinAlertWindow(startDate, now: now) {
                    anyEventInWindow = true
                    break
                }
            }
            if anyEventInWindow { break }
        }

        if !anyEventInWindow {
            print("🔔 [LOCAL_ALERTS] no events start within 5 days — desired alert map is empty")
            return []
        }

        for bandName in schedule.schedulingData {
            guard let bandSchedule = schedule.schedulingData[bandName.0] else {
                print("[YEAR_CHANGE_DEBUG] syncLocalShowAlerts: Skipping band \(bandName.0) - no schedule data")
                continue
            }

            for startTime in bandSchedule {
                eventsScanned += 1
                if startTime.0.isZero || bandName.0.isEmpty { continue }

                guard let eventData = schedule.schedulingData[bandName.0]?[startTime.0],
                      let eventTypeValue = eventData[typeField],
                      let startTimeValue = eventData[startTimeField],
                      let dateValue = eventData[dateField],
                      let locationValue = eventData[locationField],
                      !eventTypeValue.isEmpty else {
                    print("[YEAR_CHANGE_DEBUG] syncLocalShowAlerts: Skipping event - missing required data for \(bandName.0) at \(startTime.0)")
                    continue
                }

                var recalculatedTimeIndex = calculateTimeIndexForAlert(date: dateValue, time: startTimeValue)
                if recalculatedTimeIndex == -1 {
                    recalculatedTimeIndex = startTime.0
                    parseFallbackUsed += 1
                }
                if recalculatedTimeIndex == -1 { continue }

                let showTime = Date(timeIntervalSinceReferenceDate: recalculatedTimeIndex)
                if !eventStartIsWithinAlertWindow(showTime, now: now) {
                    skippedOutsideWindow += 1
                    continue
                }

                let addToNotification = willAddToNotifications(bandName.0, eventType: eventTypeValue, startTime: startTimeValue, location: locationValue)
                if !addToNotification {
                    if bandName.0 == "Dirt" {
                        let priority = SQLitePriorityManager.shared.getPriority(for: bandName.0, profileName: "Default")
                        print("🔔 [LOCAL_ALERTS] Dirt not eligible — type=\(eventTypeValue) priority=\(priority) shows=\(getAlertForShowsValue()) mustSee=\(getMustSeeAlertValue())")
                    }
                    continue
                }

                eventsEligible += 1
                if showTime.compare(now) != .orderedDescending {
                    skippedPast += 1
                    continue
                }

                getAlertMessage(bandName.0, indexValue: showTime)
                guard let fireDate = Calendar.current.date(byAdding: .minute, value: -getMinBeforeAlertValue(), to: showTime),
                      fireDate.timeIntervalSinceNow > 0 else {
                    continue
                }

                let identifier = localShowAlertIdentifier(
                    bandName: bandName.0,
                    date: dateValue,
                    eventType: eventTypeValue,
                    location: locationValue,
                    startTime: startTimeValue
                )
                if seenIdentifiers.contains(identifier) { continue }
                seenIdentifiers.insert(identifier)
                desired.append(DesiredLocalShowAlert(identifier: identifier, message: alertTextMessage, fireDate: fireDate))
            }
        }

        desired.sort { lhs, rhs in
            if lhs.fireDate != rhs.fireDate {
                return lhs.fireDate < rhs.fireDate
            }
            return lhs.identifier < rhs.identifier
        }
        print("🔔 [LOCAL_ALERTS] desired map: bands=\(bandCount) scanned=\(eventsScanned) eligible=\(eventsEligible) scheduled=\(desired.count) skippedPast=\(skippedPast) outsideWindow=\(skippedOutsideWindow) parseFallback=\(parseFallbackUsed)")
        return desired
    }

    private func pendingNotificationRequests() -> [UNNotificationRequest] {
        let semaphore = DispatchSemaphore(value: 0)
        var requests: [UNNotificationRequest] = []
        UNUserNotificationCenter.current().getPendingNotificationRequests { pending in
            requests = pending
            semaphore.signal()
        }
        semaphore.wait()
        return requests
    }

    private func applyDesiredLocalShowAlerts(_ desired: [DesiredLocalShowAlert]) -> Bool {
        var pending = pendingNotificationRequests()
        let pendingShowIds = Set(pending.map { $0.identifier }.filter { $0.hasPrefix(Self.localShowAlertIdentifierPrefix) })
        let otherPendingCount = pending.count - pendingShowIds.count
        let availableSlots = max(Self.maxPendingLocalNotifications - otherPendingCount, 0)

        // iOS keeps only 64 pending notifications. Schedule the soonest alerts first.
        let scheduled = Array(desired.prefix(availableSlots))
        if desired.count > scheduled.count {
            print("🔔 [LOCAL_ALERTS] capping \(desired.count) desired alerts to soonest \(scheduled.count)")
        }

        let desiredIds = Set(scheduled.map { $0.identifier })
        let staleIds = pendingShowIds.subtracting(desiredIds)
        if !staleIds.isEmpty {
            print("🔔 [LOCAL_ALERTS] freeing \(staleIds.count) stale pending alerts before scheduling soonest")
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Array(staleIds))
        }

        let addGroup = DispatchGroup()
        let addLock = NSLock()
        var addFailed = false
        for alert in scheduled {
            let content = UNMutableNotificationContent()
            content.body = alert.message
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: "OnMyWayToDeath.wav"))
            let interval = max(alert.fireDate.timeIntervalSinceNow, 1)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let request = UNNotificationRequest(identifier: alert.identifier, content: content, trigger: trigger)
            addGroup.enter()
            UNUserNotificationCenter.current().add(request) { error in
                if let error = error {
                    addLock.lock()
                    addFailed = true
                    addLock.unlock()
                    print("❌ [LOCAL_ALERTS] failed to schedule \(alert.identifier): \(error.localizedDescription)")
                }
                addGroup.leave()
            }
        }

        if addGroup.wait(timeout: .now() + 10) == .timedOut {
            print("⚠️ [LOCAL_ALERTS] timed out waiting for notification adds — skipping prune so existing alerts remain")
            return false
        }
        addLock.lock()
        let failedAdds = addFailed
        addLock.unlock()
        if failedAdds {
            print("⚠️ [LOCAL_ALERTS] one or more adds failed — skipping prune so existing alerts remain")
            return false
        }

        pending = pendingNotificationRequests()
        let remainingStale = pending.map { $0.identifier }.filter {
            $0.hasPrefix(Self.localShowAlertIdentifierPrefix) && !desiredIds.contains($0)
        }
        if !remainingStale.isEmpty {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: remainingStale)
            print("🔔 [LOCAL_ALERTS] pruned \(remainingStale.count) stale pending alerts")
        }

        alertTracker = scheduled.map { $0.message }
        print("🔔 [LOCAL_ALERTS] sync complete desired=\(desired.count) scheduled=\(scheduled.count)")
        return true
    }
    
    func clearNotifications(){
        print ("sendLocalAlert! pruning all local show alerts")
        let pending = pendingNotificationRequests()
        let ids = pending.map { $0.identifier }
        if !ids.isEmpty {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        }
        alertTracker = [String]()
    }
    
    // MARK: - Timezone-Independent Time Calculation
    
    /**
     Calculate time index at alert scheduling time using CURRENT timezone.
     This ensures that if the user changes timezones, alerts are recalculated correctly
     and always fire at the same wall-clock time regardless of device timezone.
     
     - Parameters:
        - date: Date string from event data (e.g., "12/07/2025")
        - time: Time string from event data (e.g., "17:00")
     - Returns: timeIntervalSinceReferenceDate for the event, or -1 if parsing fails
     */
    private func calculateTimeIndexForAlert(date: String, time: String) -> Double {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current // Use CURRENT timezone at alert scheduling time
        
        let dateTimeString = "\(date) \(time)"
        
        // Must match ScheduleCSVImporter.calculateTimeIndex: SQLite stores canonical yyyy-MM-dd.
        let formats = [
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd H:mm",
            "yyyy-MM-dd h:mm a",
            "yyyy-MM-dd h:mma",
            "yyyy-M-d HH:mm",
            "M/d/yyyy HH:mm",      // Single digit month/day + 24-hour (e.g., "1/26/2026 15:00")
            "MM/dd/yyyy HH:mm",    // Padded + 24-hour (e.g., "01/26/2026 15:00")
            "M/d/yyyy H:mm",       // Single digit month/day/hour (e.g., "1/30/2025 17:15")
            "MM/dd/yyyy H:mm",     // Padded date + single digit hour
            "M/d/yyyy h:mm a",     // 12-hour with AM/PM
            "MM/dd/yyyy h:mm a",   // Padded + 12-hour with AM/PM
            "M/d/yyyy h:mma",      // 12-hour without space before AM/PM (e.g., "8/3/2026 2:40pm")
            "yyyy-MM-dd h:mma",
        ]
        
        for format in formats {
            formatter.dateFormat = format
            if let parsedDate = formatter.date(from: dateTimeString) {
                return parsedDate.timeIntervalSinceReferenceDate
            }
        }
        
        return -1
    }
}
