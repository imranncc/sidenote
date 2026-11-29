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

struct FolderConnectionButton:View {
    let book:Notebook
    @State private var choosing=false
    private var label:String {
        if book.course.folder != nil {return "Reconnect folder"}
        return book.hasCourseSources ? "Link for updates":"Connect folder"
    }
    var body:some View {
        Button(label,systemImage:"folder.badge.plus") {choosing=true}
            .disabled(book.importing || book.folderIsScanning).accessibilityIdentifier("connect-folder")
            .harborPicker(isPresented:$choosing,allowedContentTypes:[.folder],allowsMultipleSelection:false){ result in
                switch result {
                case .success(let selection):if let url=selection.first {book.connectFolder(url)}
                case .failure(let error):book.error=error.localizedDescription
                }
            }
    }
}

struct FolderLibraryControls:View {
    let book:Notebook
    let pickFile:()->Void
    @State private var showInfo=false
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if let status=book.folderProgress {
                HStack(spacing:10) {
                    ProgressView().controlSize(.small)
                    Text(status).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Stop"){book.stopFolderRefresh()}.foregroundStyle(rust)
                        .accessibilityIdentifier("stop-folder-refresh")
                }
            } else if let link=book.course.folder {
                HStack(spacing:12) {
                    Image(systemName:"folder.fill").foregroundStyle(rust)
                    VStack(alignment:.leading,spacing:3){
                        Text(link.name).font(.headline).lineLimit(1).truncationMode(.middle)
                        if link.paused==true {
                            Text("Updates paused").font(.caption).foregroundStyle(.secondary)
                        } else if let date=link.lastChecked {
                            Text("Checked \(date.formatted(date:.abbreviated,time:.shortened))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("Refresh",systemImage:"arrow.clockwise"){book.rescanFolder()}.accessibilityIdentifier("folder-refresh")
                    Button {showInfo=true}label:{Image(systemName:"info.circle").frame(width:36,height:40)}.accessibilityLabel("Folder details")
                }
                if let issue=book.folderIssueSummary {
                    Button(issue,systemImage:"exclamationmark.triangle"){showInfo=true}
                        .foregroundStyle(rust).multilineTextAlignment(.leading)
                }
            } else if book.hasCourseSources {
                Text("Your sources are saved on this iPad. Link a folder to follow changes in Files.").foregroundStyle(.secondary)
                FolderConnectionButton(book:book).foregroundStyle(rust)
            } else {
                Text("Use the bundled Pier readings for this exercise.").foregroundStyle(.secondary)
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:18){importChoices}
                    VStack(alignment:.leading,spacing:12){importChoices}
                }
            }
        }.font(.subheadline.weight(.medium)).padding(14).background(ivory,in:RoundedRectangle(cornerRadius:13))
            .sheet(isPresented:$showInfo){ FolderDetails(book:book) }
    }
    @ViewBuilder var importChoices:some View {
        FolderConnectionButton(book:book).buttonStyle(.borderedProminent).tint(navy).foregroundStyle(ivory)
        if book.courseID=="Harbor" {
            Button("Open Harbor.sidenotecourse",systemImage:"doc",action:pickFile).foregroundStyle(rust)
        } else {
            Button("Choose files",systemImage:"doc",action:pickFile).foregroundStyle(rust)
        }
    }
}

private struct FolderDetails:View {
    let book:Notebook
    @State private var confirming=false
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationStack {
            List {
                if let link=book.course.folder {
                    Section {
                        Label(link.name,systemImage:"folder").font(.headline)
                        if let issue=link.accessIssue {Text(issue).foregroundStyle(rust)}
                        else if link.paused==true {Text("Updates paused. Tap Refresh to resume.")}
                        else {
                            Text("Sidenote checks for changes when you return. The original files stay in Files. Hidden items, duplicates, archives and build folders are skipped.")
                        }
                        if let issue=link.packProblem {Text(issue).foregroundStyle(rust)}
                    }
                    if let pending=link.waiting,!pending.isEmpty {
                        Section {
                            if link.accessIssue==nil {
                                Button(pending.count>12 ? "Request 12 downloads":"Request downloads",systemImage:"icloud.and.arrow.down") {
                                    book.downloadWaitingFiles();dismiss()
                                }.disabled(book.folderIsScanning)
                            }
                            Text("Your saved sources are still available. In Files, download missing items and then tap Refresh in Sidenote.")
                            ForEach(pending,id:\.self){path in Text(path).font(.footnote).textSelection(.enabled)}
                        } header:{Text("Waiting for download · \(pending.count)")}
                    }
                    if !link.issues.isEmpty {
                        Section("Couldn’t read · \(link.unavailable)") {
                            ForEach(Array(link.issues.enumerated()),id:\.offset){item in Text(item.element).font(.footnote).textSelection(.enabled)}
                        }
                    }
                    Section {
                        FolderConnectionButton(book:book)
                        Button("Disconnect",role:.destructive){confirming=true}.accessibilityIdentifier("folder-disconnect")
                    }
                }
            }.navigationTitle("Folder details").navigationBarTitleDisplayMode(.inline)
                .toolbar{Button("Done"){dismiss()}}
        }.tint(navy)
            .onChange(of:book.course.folder?.id){_,_ in dismiss()}
            .confirmationDialog("Disconnect this folder?",isPresented:$confirming,titleVisibility:.visible) {
                Button("Disconnect folder",role:.destructive){book.unlinkFolder()}
                Button("Cancel",role:.cancel){}
            } message:{
                Text((book.sharesTutorBookmark ? "This will also disconnect the Mac tutor that uses this folder. ":"")+"Linked search results will be removed. Your notebook, imported copies and the original files will stay in place.")
            }
    }
}
