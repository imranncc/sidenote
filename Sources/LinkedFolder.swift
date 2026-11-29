import SwiftUI
import UniformTypeIdentifiers

extension Notebook {
    var hasCourseSources:Bool { !files.isEmpty }
    var folderIsScanning:Bool { folderTask != nil }
    var needsCourseSetup:Bool { !hasCourseSources && course.folder==nil && !folderIsScanning && !importing }
    var folderProgress:String? { folderIsScanning ? scanningFolderStatus:nil }
    var folderIssueSummary:String? { course.folder?.issueSummary }
    var sourceStatus:String {
        let count=index.sourceCount
        let saved="\(count) \(count==1 ? "source":"sources")"
        if let link=course.folder {
            if link.accessIssue != nil {return "\(saved) · Folder offline"}
            if link.paused==true {return "\(saved) · Updates paused"}
            return "\(saved) · Linked to \(link.name)"
        }
        if hasCourseSources {return "\(saved) · Saved on iPad"}
        if folderIsScanning {return "Opening course folder…"}
        return importing ? "Adding sources…":"No sources yet"
    }
    func connectFolder(_ url:URL) {
        guard permitsFixture(url) else {error="Use only the bundled Harbor exercise.";return}
        guard !importing,!locked else{return}
        // Retain the security scope before the picker callback returns.
        startFolderScan(selected:FolderAccess(url:url),automatic:false)
    }
    func refreshLinkedFolderIfNeeded() {
        guard let link=course.folder,!importing,!locked,!busy,!folderIsScanning,link.paused != true else{return}
        let revision=FolderScanner.packRevision
        let needsUpgrade=courseID=="Harbor" && !hasCurrentPack && link.packageRevision != revision
        // Foreground checks are quiet and infrequent. An explicit refresh is
        // always available, even if a previously requested download failed.
        let waiting=link.waiting?.isEmpty==false || (link.packProblem != nil && link.packageStamp==nil)
        let interval:TimeInterval=waiting ? 120:900
        if !needsUpgrade,link.initialScan != true,let last=link.lastChecked,Date().timeIntervalSince(last)<interval{return}
        startFolderScan(selected:nil,automatic:true)
    }
    func rescanFolder() {
        guard course.folder != nil,!importing,!locked,!folderIsScanning else{return}
        startFolderScan(selected:nil,automatic:false)
    }
    func downloadWaitingFiles() {
        guard course.folder != nil,!importing,!locked,!folderIsScanning else{return}
        startFolderScan(selected:nil,automatic:false,download:true)
    }
    func endFolderScan() {
        // Switching courses or importing a file must never wait for a file
        // provider. Reject late progress and results from the previous run.
        folderRun=UUID()
        folderTask?.cancel()
        folderTask=nil
        scanningFolderStatus=""
    }
    func stopFolderRefresh() {
        guard folderIsScanning else{return}
        endFolderScan()
        if var link=course.folder {
            link.paused=true
            try? saveLink(link,documents:nil)
            notice="Folder updates paused. Tap Refresh to resume."
        }
    }
    private func startFolderScan(selected:FolderAccess?,automatic:Bool,download:Bool=false) {
        endFolderScan()
        let previous=course.folder
        let courseAtStart=courseID
        let root=directory
        let core=courseAtStart=="Harbor"
        let token=folderRun
        scanningFolderStatus=selected==nil ? "Checking for changes…":"Opening the selected folder…"
        folderTask=Task { @MainActor [self] in
            let timeout=Task { @MainActor [weak self] in
                // Also bound directory metadata and bookmark calls. Those may
                // stall outside NSFileCoordinator when a provider goes offline.
                var prior=self?.scanningFolderStatus
                while !Task.isCancelled {
                    do {try await Task.sleep(for:.seconds(60))} catch {return}
                    guard let self,self.folderRun==token else{return}
                    if prior==self.scanningFolderStatus {
                        self.endFolderScan()
                        self.folderOffline("Files stopped responding. Download the folder in Files and tap Refresh.")
                        return
                    }
                    prior=self.scanningFolderStatus
                }
            }
            defer {
                timeout.cancel()
                if folderRun==token {
                    folderTask=nil
                    scanningFolderStatus=""
                }
            }
            do {
                let opening=Task.detached(priority:.userInitiated) { ()throws->(FolderAccess,FolderLink,Bool) in
                    let access:FolderAccess
                    if let selected {access=selected}
                    else if let previous {access=try FolderAccess(previous)}
                    else {throw CancellationError()}
                    let same=selected==nil || (previous.flatMap{try? FolderAccess($0).url.standardizedFileURL}==access.url.standardizedFileURL)
                    let link=try access.renewed(same ? previous:nil,force:selected != nil)
                    return (access,link,same)
                }
                let (access,opened,same)=try await opening.value
                guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                var link=opened
                link.accessIssue=nil;link.paused=false
                if !same {link.initialScan=true}
                // Persist the user's choice as soon as Files grants access.
                // Relaunching halfway through an import resumes this folder.
                if selected != nil || previous?.accessIssue != nil || previous?.paused==true {
                    try saveLink(link,documents:same ? nil:independentSources())
                    if !same,let previous {clearFolderDatabase(previous)}
                }
                var requested=false
                if core {
                    let pack=access.url.appendingPathComponent("Harbor.sidenotecourse")
                    let seeded=hasCurrentPack
                    let prior=link
                    // An upgrade can arrive as a cloud placeholder even when
                    // the old course was saved on the iPad. Request just this
                    // known package once per revision, or on an explicit refresh.
                    let fetchPack = !automatic || prior.packageRevision != FolderScanner.packRevision
                    var state=await Task.detached(priority:.utility) {
                        FolderScanner.packageState(at:pack,previous:prior,current:seeded,request:fetchPack)
                    }.value
                    guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                    if state.requested {
                        scanningFolderStatus="Getting the updated course from iCloud…"
                        for _ in 0..<8 {
                            try await Task.sleep(for:.seconds(1))
                            guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                            let check=await Task.detached(priority:.utility) {
                                FolderScanner.packageState(at:pack,previous:prior,current:seeded,request:false)
                            }.value
                            guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                            if check.read || check.stamp != nil {state=check;break}
                        }
                    }
                    link.packageRevision=FolderScanner.packRevision
                    link.packProblem=state.issue
                    requested=state.requested
                    if state.read {
                        scanningFolderStatus=hasCourseSources ? "Checking the library update…":"Adding the course library…"
                        do {
                            let batch=try await Task.detached(priority:.userInitiated) {
                                try CourseImport.read([pack],progress:{_ in})
                            }.value
                            defer {try? FileManager.default.removeItem(at:batch.staging)}
                            guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                            if batch.core {
                                _=try mergeBatch(batch)
                                link.packageStamp=state.stamp
                                link.packProblem=nil
                            } else {
                                link.packageStamp=state.stamp
                                link.packProblem="Sidenote couldn’t open this course package. The original folder is still available."
                            }
                        } catch {
                            guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                            link.packProblem="The package is unavailable. Your saved library is still here."
                        }
                    }
                    link.seeded=hasCurrentPack
                    if link.seeded {link.packProblem=nil}
                    if link != course.folder {try saveLink(link,documents:nil)}
                }
                let snapshot=files
                let sourceLink=link
                let progress:@Sendable(String)->Void = { label in
                    Task { @MainActor in
                        if self.folderRun==token,self.folderIsScanning,self.courseID==courseAtStart {self.scanningFolderStatus=label}
                    }
                }
                let early:@Sendable(FolderScanner.Report)->Void = { result in
                    Task { @MainActor in
                        guard self.folderRun==token,self.folderIsScanning,self.courseID==courseAtStart else{return}
                        self.publishExamSources(result.documents)
                    }
                }
                scanningFolderStatus="Checking for changes…"
                let worker=Task.detached(priority:automatic ? .utility:.userInitiated) {
                    try FolderScanner.scan(access,link:sourceLink,core:core,previous:snapshot,directory:root,
                                           fetch:download ? 12:(selected != nil ? -1:0),checkpoint:early,progress:progress)
                }
                let result=try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {worker.cancel()}
                guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                let newKeys=Set(result.documents.map(\.key))
                var updated=independentSources().filter{!newKeys.contains($0.key)}
                // A student can exclude or restore a file while the background
                // scan is in progress. Preserve their latest choice.
                let flags=Dictionary(files.map{($0.key,$0.removed==true)},uniquingKeysWith:{_,v in v})
                updated+=result.documents.map { value in
                    var item=value
                    if let flag=flags[item.key] {item.removed=flag}
                    return item
                }
                let oldKeys=Set(files.compactMap{$0.linked?.version})
                let keeping=Set(result.documents.compactMap{$0.linked?.version})
                let changed = !same || result.changed>0 || oldKeys != keeping || previous?.bookmark != result.link.bookmark || previous?.pathsByKey != result.link.pathsByKey
                try saveLink(result.link,documents:changed ? updated:nil)
                if changed {
                    let dbURL=result.link.database(in:root)
                    await Task.detached(priority:.utility) {
                        try? FolderDatabase(dbURL,writing:true).prune(keeping:keeping)
                    }.value
                }
                guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                if !automatic {
                    if result.downloadsRequested>0 || requested {
                        notice="Downloads requested. Available sources are ready to use."
                    } else if result.link.problemCount>0 {
                        notice="\(index.sourceCount) sources ready. See folder details for unavailable files."
                    } else {
                        notice="\(index.sourceCount) sources ready in \(courseTitle)."
                    }
                }
            } catch is CancellationError {return}
            catch {
                guard folderRun==token,courseID==courseAtStart,!Task.isCancelled else{return}
                let message="Files couldn’t open the folder. Your notes and saved sources are safe. Try Refresh or reconnect the folder."
                if selected != nil && course.folder?.id==previous?.id {self.error=message}
                else {folderOffline(message)}
            }
        }
    }
    private func folderOffline(_ message:String) {
        if var link=course.folder {
            link.accessIssue=message
            link.lastChecked=Date()
            link.initialScan=false
            link.packageRevision=FolderScanner.packRevision
            try? saveLink(link,documents:nil)
        } else {error=message}
    }
    private func publishExamSources(_ scanned:[CourseFile]) {
        let previous=Set(files.map(\.key))
        let samples=scanned.filter {
            guard !previous.contains($0.key),let path=$0.linked?.path else{return false}
            return path.lowercased().hasPrefix("test-exam-materials/") && path.split(separator:"/").count==2
        }
        if !samples.isEmpty {try? commitFiles(files+samples)}
    }
}
