import SwiftUI
import AppKit
import Darwin
import UniformTypeIdentifiers
#if canImport(Sparkle)
import Sparkle
#endif

struct ReleaseVersion: Comparable {
 let parts: [Int]
 init?(_ text: String) {
  let raw = text.hasPrefix("v") ? String(text.dropFirst()) : text
  let components = raw.split(separator: ".", omittingEmptySubsequences: false)
  guard components.count == 3, components.allSatisfy({ !$0.isEmpty && $0.allSatisfy({ $0.isASCII && $0.isNumber }) }),
        let major = Int(components[0]), let minor = Int(components[1]), let patch = Int(components[2]) else { return nil }
  parts = [major, minor, patch]
 }
 static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}
struct GitHubRelease: Decodable {
 let tag_name: String
 let html_url: String
 let draft: Bool
}
final class UpdateChecker {
 static let shared = UpdateChecker()
 private var started = false
 func check() {
  guard !started else { return }; started = true
  guard let currentText = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String,
        let current = ReleaseVersion(currentText),
        let api = URL(string:"https://api.github.com/repos/OGVR/Naming/releases?per_page=30") else { return }
  var request = URLRequest(url:api); request.timeoutInterval = 10
  request.setValue("application/vnd.github+json", forHTTPHeaderField:"Accept")
  URLSession.shared.dataTask(with:request) { data,response,error in
   guard error == nil, let response = response as? HTTPURLResponse, response.statusCode == 200,
         let data = data, let releases = try? JSONDecoder().decode([GitHubRelease].self, from:data) else { return }
   let candidates = releases.compactMap { release -> (ReleaseVersion, URL)? in
    guard !release.draft, let version = ReleaseVersion(release.tag_name), version > current,
          let url = URL(string:release.html_url), url.scheme == "https", url.host?.lowercased() == "github.com",
          url.path.hasPrefix("/OGVR/Naming/releases/tag/") else { return nil }
    return (version,url)
   }
   guard let latest = candidates.max(by: { $0.0 < $1.0 }) else { return }
   DispatchQueue.main.async {
    let alert = NSAlert(); alert.messageText = "새 버전이 나왔어요"
    alert.informativeText = "Naming \(latest.0.parts.map(String.init).joined(separator:".")) 버전을 다운로드할 수 있어요."
    alert.addButton(withTitle:"다운로드 페이지 열기"); alert.addButton(withTitle:"나중에")
    if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(latest.1) }
   }
  }.resume()
 }
}

struct FileItem: Identifiable { let id = UUID(); var url: URL; var proposed: String; var normalizeForWindows = false }
enum Action: String, CaseIterable { case replace = "글자 바꾸기", add = "앞·뒤에 추가", remove = "글자 지우기", digits = "숫자 정리", pad = "자릿수 맞춤", number = "번호 붙이기", ext = "확장자 바꾸기·지우기", korean = "윈도우용 한글 이름" }
final class AppDelegate: NSObject, NSApplicationDelegate {
 #if canImport(Sparkle)
 let updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
 #endif
 func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
 func applicationDidFinishLaunching(_ notification: Notification) {
  if let url = Bundle.main.url(forResource:"Naming",withExtension:"icns"), let image = NSImage(contentsOf:url) { NSApp.applicationIconImage = image }
  #if !canImport(Sparkle)
  UpdateChecker.shared.check()
  #endif
 }

}
struct UpdateCommands: Commands {
 var body: some Commands {
 #if canImport(Sparkle)
 CommandGroup(after:.appInfo) { Button("업데이트 확인…") { (NSApp.delegate as? AppDelegate)?.updaterController.checkForUpdates(nil) } }
 #else
 CommandGroup(after:.appInfo) { Button("업데이트 확인…") { UpdateChecker.shared.check() } }
 #endif
 }
}
@main struct Naming: App { @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate; @StateObject var model = Model(); var body: some Scene { WindowGroup("Naming") { ContentView().environmentObject(model).frame(minWidth: 900, minHeight: 580) }.commands { UpdateCommands() } } }
final class Model: ObservableObject {
 @Published var treeRoot: URL?; @Published var files: [FileItem] = []; @Published var selected: UUID?; @Published var history: [String] = ["파일을 추가하고 작업을 선택하세요."]; @Published var error: String?; @Published var undo: [(URL,URL)] = []
 func diskName(_ url:URL)->String {
  let parent=url.deletingLastPathComponent().path
  return (try? FileManager.default.contentsOfDirectory(atPath:parent).first(where:{$0 == url.lastPathComponent})) ?? url.lastPathComponent
 }
 func rawRename(_ source:String,_ target:String) throws {
  let status=source.withCString { from in target.withCString { to in Darwin.renamex_np(from,to,UInt32(RENAME_EXCL)) } }
  if status != 0 {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno),userInfo:[NSFilePathErrorKey:target])}
 }
 var activeTreeRoot: URL? {
  guard let root=treeRoot, !files.isEmpty else {return nil}
  let parts=root.standardizedFileURL.pathComponents
  return files.allSatisfy { Array($0.url.standardizedFileURL.pathComponents.prefix(parts.count)) == parts } ? root : nil
 }
 func validFolderName(_ name:String)->Bool {
  !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains(":") && !name.unicodeScalars.contains(where:{$0.value == 0})
 }
 func addURLs(_ urls: [URL]) { var added = 0; for url in urls where url.isFileURL && !files.contains(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) { files.append(FileItem(url:url, proposed:diskName(url))); added += 1 }; if added > 0 { history.append("\(added)개 항목을 추가했어요.") } }
 func add() { let panel=NSOpenPanel(); panel.allowsMultipleSelection=true; panel.canChooseFiles=true; panel.canChooseDirectories=true; panel.prompt="추가"; if panel.runModal() == .OK { addURLs(panel.urls) } }
 func isParentOfAnotherSelection(_ item:FileItem)->Bool {
  let parent=item.url.standardizedFileURL.path
  guard (try? FileManager.default.attributesOfItem(atPath:parent)[.type] as? FileAttributeType) == .typeDirectory else {return false}
  let prefix=parent.hasSuffix("/") ? parent : parent+"/"
  return files.contains { $0.id != item.id && $0.url.standardizedFileURL.path.hasPrefix(prefix) }
 }
 func proposedName(_ action:Action, _ item:FileItem, _ index:Int, _ first:String, _ second:String, _ mode:Int)->String {
  if action != .korean && isParentOfAnotherSelection(item) {return item.proposed}
  let adjustedIndex = action == .number ? files.prefix(index).filter { !isParentOfAnotherSelection($0) }.count : index
  let result=make(action,item.proposed,adjustedIndex,first,second,mode)
  return item.normalizeForWindows ? result.precomposedStringWithCanonicalMapping : result
 }
 func split(_ name:String)->(String,String) { let ns=name as NSString; let ext=ns.pathExtension; if ext.isEmpty || name.hasPrefix(".") && !name.dropFirst().contains(".") { return (name, "") }; return (ns.deletingPathExtension, "."+ext) }
 func make(_ action:Action, _ name:String, _ index:Int, _ first:String, _ second:String, _ mode:Int)->String { let (base,ext)=split(name); switch action {
 case .replace: return (first.isEmpty ? base : base.replacingOccurrences(of:first,with:second))+ext
 case .add: return mode == 0 ? first+base+ext : base+first+ext
 case .remove: return (mode == 1 ? "" : first.isEmpty ? base : base.replacingOccurrences(of:first,with:""))+ext
 case .digits: return String(base.filter { mode == 0 ? $0.isNumber : !$0.isNumber })+ext
 case .pad: let width=max(1,min(5,Int(first) ?? 3)); return base.replacingOccurrences(of:"[0-9]+",with:"$0",options:.regularExpression).paddingNumbers(width:width)+ext
 case .number: let (n,overflow)=(Int(first) ?? 1).addingReportingOverflow(index); guard !overflow && n >= 0 && n <= 99999 else {return name}; let width=max(1,min(5,Int(second) ?? 2)); let number=String(format:"%0*lld",width,Int64(n)); return mode == 0 ? number+"_"+base+ext : base+"_"+number+ext
 case .ext: let clean=first.trimmingCharacters(in:CharacterSet(charactersIn:". ")); return base+(mode == 1 || clean.isEmpty ? "" : "."+clean)
 case .korean: return name.precomposedStringWithCanonicalMapping
 } }
 func validate(_ names:[String], dest:URL?, copying:Bool)->String? {
  guard names.count == files.count else {return "파일 목록이 바뀌었어요. 다시 시도해 주세요."}
  if copying && files.contains(where:{isParentOfAnotherSelection($0)}) {return "폴더와 안의 항목을 함께 복사하려면 ‘폴더 살펴보기’에서 같은 최상위 폴더를 선택해 주세요."}
  var seen=Set<String>()
  for (i,f) in files.enumerated() {
   let name=names[i]
   if name.isEmpty || name == "." || name == ".." || name.contains("/") || name.contains(":") || name.unicodeScalars.contains(where:{$0.value == 0}) {return "사용할 수 없는 이름이 있어요: \(name)"}
   guard FileManager.default.fileExists(atPath:f.url.path) else {return "파일을 찾을 수 없어요: \(f.url.lastPathComponent)"}
   if isParentOfAnotherSelection(f) && name != diskName(f.url) {return "폴더와 그 안의 항목을 함께 선택했어요. 폴더 이름을 먼저 되돌린 뒤 다시 시도해 주세요: \(diskName(f.url))"}
   let parent=dest ?? f.url.deletingLastPathComponent()
   if let dest=dest, (try? FileManager.default.attributesOfItem(atPath:f.url.path)[.type] as? FileAttributeType) == .typeDirectory {
    let sourceParts=f.url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    let destParts=dest.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    if Array(destParts.prefix(sourceParts.count)) == sourceParts {return "선택한 폴더의 안에는 그 폴더를 저장할 수 없어요: \(diskName(f.url))"}
   }
   let target=parent.appendingPathComponent(name)
   let key=target.path.precomposedStringWithCanonicalMapping.lowercased()
   if !seen.insert(key).inserted {return "같은 이름이 겹쳐요: \(name)"}
   if FileManager.default.fileExists(atPath:target.path) && (copying || target.standardizedFileURL != f.url.standardizedFileURL) {return "같은 이름의 파일이 이미 있어요: \(name)"}
  }
  return nil
 }

 func makeDirectoryExclusive(_ path:String) throws {
  let result=path.withCString { Darwin.mkdir($0,mode_t(0o700)) }
  if result != 0 {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno),userInfo:[NSFilePathErrorKey:path])}
 }
 func copyTree(root:URL,folderName:String) {
  guard validFolderName(folderName) else {error="새 폴더 이름을 확인해 주세요.";return}
  if FileManager.default.fileExists(atPath:root.appendingPathComponent(folderName).path) {error="같은 이름의 폴더가 이미 있어요. 새 폴더 이름을 바꿔 주세요.";return}
  let rootParts=root.standardizedFileURL.pathComponents
  let selected=files.filter {$0.url.standardizedFileURL.pathComponents != rootParts}
  guard !selected.isEmpty else {error="새 폴더에 넣을 파일이나 하위 폴더를 선택해 주세요.";return}
  let selectedDirs=Dictionary(uniqueKeysWithValues: selected.filter { item in
   (try? FileManager.default.attributesOfItem(atPath:item.url.path)[.type] as? FileAttributeType) == .typeDirectory
  }.map {($0.url.standardizedFileURL.path,$0)})
  struct Plan {let item:FileItem;let destination:[String];let isContainer:Bool}
  var plans:[Plan]=[];var targets=Set<String>()
  for f in selected {
   let parts=f.url.standardizedFileURL.pathComponents
   guard parts.count > rootParts.count && Array(parts.prefix(rootParts.count)) == rootParts else {error="선택한 폴더 밖의 항목이 있어요. 목록을 확인해 주세요.";return}
   guard FileManager.default.fileExists(atPath:f.url.path) else {error="파일을 찾을 수 없어요: \(f.url.lastPathComponent)";return}
   guard validFolderName(f.proposed) else {error="사용할 수 없는 이름이 있어요: \(f.proposed)";return}
   if isParentOfAnotherSelection(f) && f.proposed != diskName(f.url) {error="함께 선택한 폴더의 이름을 먼저 되돌려 주세요: \(diskName(f.url))";return}
   let relative=Array(parts.dropFirst(rootParts.count)); var originalPrefix=root.standardizedFileURL.path;var destination:[String]=[]
   for component in relative.dropLast() {
    originalPrefix += (originalPrefix == "/" ? "" : "/") + component
    destination.append(selectedDirs[originalPrefix]?.proposed ?? component)
   }
   destination.append(f.proposed)
   let key=destination.joined(separator:"/").precomposedStringWithCanonicalMapping.lowercased()
   guard targets.insert(key).inserted else {error="저장할 이름이 겹쳐요: \(f.proposed)";return}
   plans.append(Plan(item:f,destination:destination,isContainer:selectedDirs[f.url.standardizedFileURL.path] != nil && isParentOfAnotherSelection(f)))
  }
  plans.sort { $0.destination.count < $1.destination.count }
  let output=root.path+(root.path == "/" ? "" : "/")+folderName
  var createdDirs=Set<String>();var completed=0
  do {
   try makeDirectoryExclusive(output)
   for plan in plans {
    var current=output
    for component in plan.destination.dropLast() {
     current += "/"+component
     let key=current.precomposedStringWithCanonicalMapping.lowercased()
     if !createdDirs.contains(key) {try makeDirectoryExclusive(current);createdDirs.insert(key)}
    }
    let target=current+"/"+plan.destination.last!
    if plan.isContainer {
     let key=target.precomposedStringWithCanonicalMapping.lowercased()
     if !createdDirs.contains(key) {try makeDirectoryExclusive(target);createdDirs.insert(key)}
     if plan.item.normalizeForWindows {
      let targetURL=URL(fileURLWithPath:current,isDirectory:true).appendingPathComponent(plan.item.proposed)
      if Array(diskName(targetURL).utf8) != Array(plan.item.proposed.utf8) {throw NSError(domain:"Naming",code:2,userInfo:[NSLocalizedDescriptionKey:"저장 위치에서 한글 형식을 유지하지 못했어요: \(plan.item.proposed)"])}
     }
    } else {
     let temporary=current+"/.naming-"+UUID().uuidString
     do {try FileManager.default.copyItem(atPath:plan.item.url.path,toPath:temporary);try rawRename(temporary,target)} catch {
      if FileManager.default.fileExists(atPath:temporary) {do {try FileManager.default.removeItem(atPath:temporary)} catch {throw NSError(domain:"Naming",code:3,userInfo:[NSLocalizedDescriptionKey:"임시 사본을 지우지 못했어요: \(temporary)"])}}
      throw error
     }
     completed += 1
     if plan.item.normalizeForWindows {
      let parentURL=URL(fileURLWithPath:current,isDirectory:true)
      let targetURL=parentURL.appendingPathComponent(plan.item.proposed)
      if Array(diskName(targetURL).utf8) != Array(plan.item.proposed.utf8) {throw NSError(domain:"Naming",code:2,userInfo:[NSLocalizedDescriptionKey:"저장 위치에서 한글 형식을 유지하지 못했어요: \(plan.item.proposed)"])}
     }
    }
   }
   undo=[];history.append("새 폴더에 \(completed)개 항목을 복사했어요: \(folderName)")
  } catch {
   self.error="새 폴더에 \(completed)개 항목을 복사한 뒤 중단했어요. 완료된 항목은 유지됩니다. \(error.localizedDescription)"
  }
 }
 func save(folder:Bool,copy:Bool,treeFolderName:String = "Naming 결과") {
  guard !files.isEmpty else {return}
  if copy, let root=activeTreeRoot {copyTree(root:root,folderName:treeFolderName);return}
  var dest:URL?
  if folder {let p=NSOpenPanel();p.canChooseFiles=false;p.canChooseDirectories=true;p.canCreateDirectories=true;p.prompt="저장할 폴더 선택";guard p.runModal() == .OK else{return};dest=p.url}
  if let msg=validate(files.map{$0.proposed},dest:dest,copying:copy){error=msg;return}
  var completed:[(URL,URL)]=[];let containsNormalization=files.contains{$0.normalizeForWindows}
  do {
   for i in files.indices {
    let f=files[i];let parent=dest ?? f.url.deletingLastPathComponent();let target=parent.appendingPathComponent(f.proposed)
    if f.normalizeForWindows {
     let originalName=diskName(f.url)
     let originalPath=f.url.deletingLastPathComponent().path+"/"+originalName
     let targetPath=parent.path+"/"+f.proposed
     let sameFolder=parent.standardizedFileURL == f.url.deletingLastPathComponent().standardizedFileURL
     if !copy && sameFolder && Array(originalName.utf8)==Array(f.proposed.utf8) {files[i].normalizeForWindows=false;continue}
     let temporary=parent.appendingPathComponent(".naming-"+UUID().uuidString)
     if copy {try FileManager.default.copyItem(at:f.url,to:temporary)} else {try FileManager.default.moveItem(at:f.url,to:temporary)}
     do {try rawRename(temporary.path,targetPath)} catch {
      do {if copy {try FileManager.default.removeItem(at:temporary)} else {try rawRename(temporary.path,originalPath)}} catch {throw NSError(domain:"Naming",code:1,userInfo:[NSLocalizedDescriptionKey:"파일을 복구하지 못했어요. 파일 위치: \(temporary.path)"])}
      throw error
     }
     if !copy {files[i].url=target;files[i].normalizeForWindows=false}
     completed.append((f.url,target))
     let actual=diskName(target)
     if Array(actual.utf8) != Array(f.proposed.utf8) {throw NSError(domain:"Naming",code:2,userInfo:[NSLocalizedDescriptionKey:"저장 위치에서 한글 형식을 유지하지 못했어요: \(f.proposed)"])}
    } else {
     if target.standardizedFileURL == f.url.standardizedFileURL && !copy {continue}
     if copy {try FileManager.default.copyItem(at:f.url,to:target)} else {try FileManager.default.moveItem(at:f.url,to:target);files[i].url=target}
     completed.append((f.url,target))
    }
   }
   undo = copy || containsNormalization ? [] : completed
   history.append("\(completed.count)개 항목을 \(copy ? "복사" : "변경")했어요.")
   if containsNormalization && !copy && !completed.isEmpty {history.append("한글 형식을 바꾼 작업은 자동으로 되돌릴 수 없어요.")}
  } catch {
   undo = copy || containsNormalization ? [] : completed
   self.error="일부 항목을 처리하지 못했어요. \(completed.count)개 완료: \(error.localizedDescription)"
  }
 }

 func undoLast() {
  while let (original,current)=undo.last {
   do {
    guard !FileManager.default.fileExists(atPath:original.path) else {throw NSError(domain:"되돌리기",code:1,userInfo:[NSLocalizedDescriptionKey:"원래 위치에 같은 이름이 있어요: \(original.lastPathComponent)"])}
    try FileManager.default.moveItem(at:current,to:original)
    if let i=files.firstIndex(where:{$0.url==current}) {files[i].url=original;files[i].proposed=diskName(original)}
    undo.removeLast()
   } catch {self.error="일부 항목을 되돌리지 못했어요. 남은 항목 \(undo.count)개: \(error.localizedDescription)";return}
  }
  history.append("마지막 변경을 되돌렸어요.")
 }

}
extension String { func paddingNumbers(width:Int)->String { guard let rx=try? NSRegularExpression(pattern:"[0-9]+") else{return self}; let original=self as NSString; var result=self; for match in rx.matches(in:self,range:NSRange(location:0,length:original.length)).reversed() { let part=original.substring(with:match.range); let replacement=String(repeating:"0",count:max(0,width-part.count))+part; if let range=Range(match.range,in:result){result.replaceSubrange(range,with:replacement)} }; return result } }
struct WindowCloseHandler: NSViewRepresentable {
 final class Coordinator {
  var observer: NSObjectProtocol?
  weak var observedWindow: NSWindow?
  deinit { if let observer=observer { NotificationCenter.default.removeObserver(observer) } }
  func observe(_ window:NSWindow) {
   guard observedWindow !== window else { return }
   if let observer=observer { NotificationCenter.default.removeObserver(observer) }
   observedWindow=window
   observer=NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:window,queue:.main) { _ in NSApp.terminate(nil) }
  }
 }
 func makeCoordinator()->Coordinator { Coordinator() }
 func makeNSView(context:Context)->NSView { let view=NSView(); DispatchQueue.main.async { if let window=view.window {context.coordinator.observe(window)} }; return view }
 func updateNSView(_ view:NSView,context:Context) { DispatchQueue.main.async { if let window=view.window {context.coordinator.observe(window)} } }
}
final class FolderNode: ObservableObject, Identifiable {
 let id = UUID()
 let url: URL
 let isFolder: Bool
 let isLink: Bool
 @Published var children: [FolderNode] = []
 @Published var didLoad = false
 @Published var loadError: String?
 init(url: URL, isFolder: Bool, isLink: Bool = false) { self.url=url; self.isFolder=isFolder; self.isLink=isLink }
 func load() {
  guard isFolder && !isLink && !didLoad else { return }
  didLoad=true
  do {
   let keys:[URLResourceKey] = [.isDirectoryKey,.isSymbolicLinkKey]
   let urls=try FileManager.default.contentsOfDirectory(at:url,includingPropertiesForKeys:keys,options:[.skipsHiddenFiles])
   children=urls.map { child in
    let values=try? child.resourceValues(forKeys:Set(keys))
    return FolderNode(url:child,isFolder:values?.isDirectory == true,isLink:values?.isSymbolicLink == true)
   }.sorted { a,b in
    if a.isFolder != b.isFolder {return a.isFolder}
    return a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent) == .orderedAscending
   }
  } catch {loadError="이 폴더를 열 수 없어요: \(error.localizedDescription)"}
 }
}
struct FolderTreeRow: View {
 @ObservedObject var node: FolderNode
 @Binding var selection: Set<URL>
 @State private var expanded=false
 var title: some View {
  HStack(spacing:7) {
   Toggle("",isOn:Binding(get:{selection.contains(node.url)},set:{checked in if checked {selection.insert(node.url)} else {selection.remove(node.url)}})).toggleStyle(.checkbox).labelsHidden().accessibilityLabel("\(node.url.lastPathComponent) 선택")
   Image(systemName:node.isFolder ? "folder" : "doc").foregroundColor(node.isFolder ? .accentColor : .secondary).frame(width:18)
   Text(node.url.lastPathComponent).lineLimit(1)
   if node.isLink {Text("별칭").font(.caption).foregroundColor(.secondary)}
  }.font(.system(size:12)).padding(.vertical,3)
 }
 var body: some View {
  if node.isFolder && !node.isLink {
   DisclosureGroup(isExpanded:$expanded) {
    if let error=node.loadError {Text(error).font(.caption).foregroundColor(.secondary).padding(.vertical,4)}
    else if node.didLoad && node.children.isEmpty {Text("폴더가 비어 있어요.").font(.caption).foregroundColor(.secondary).padding(.vertical,4)}
    ForEach(node.children) { child in FolderTreeRow(node:child,selection:$selection) }
   } label: {title}.onChange(of:expanded) { value in if value {node.load()} }
  } else {title.padding(.leading,20)}
 }
}
struct ContentView: View {
 @EnvironmentObject var m:Model; @State var action:Action?; @State var first=""; @State var second=""; @State var mode=0; @State var saveSheet=false; @AppStorage("saveInFolder") var folder=false; @AppStorage("saveCopy") var copy=true; @State var dragging=false; @State var feedbackSheet=false; @State var helpSheet=false; @State var developerSheet=false; @State var supportSheet=false; @State var folderTree: FolderNode?; @State var treeSelection: Set<URL> = []; @State var outputFolderName="Naming 결과"; @State var editingFile: FileItem?; @State var editedName=""
 var body: some View {
  VStack(spacing:0) {
   VStack(alignment:.leading,spacing:8) {
    Text("이름 바꾸기").font(.system(size:12,weight:.semibold))
    HStack(spacing:8) {actionChip(.replace);actionChip(.add);actionChip(.remove);actionChip(.digits);Spacer(minLength:0)}
    HStack(spacing:8) {actionChip(.pad);actionChip(.number);actionChip(.ext);actionChip(.korean);Spacer(minLength:0)}
   }.controlSize(.regular).padding(.horizontal,22).padding(.vertical,9).frame(maxWidth:.infinity,alignment:.leading).background(Color(nsColor:.controlBackgroundColor).opacity(0.45))
   Divider()
   VStack(spacing:0) {
    HStack(spacing:10) {
     Text("파일 목록").font(.system(size:13,weight:.semibold));Text("이름을 더블클릭해 개별 수정").font(.caption).foregroundColor(.secondary);Text("\(m.files.count)").font(.system(size:11,weight:.semibold)).foregroundColor(.accentColor).padding(.horizontal,8).padding(.vertical,4).background(Color(red:0.08,green:0.26,blue:0.88).opacity(0.08)).clipShape(Capsule())
     Spacer()
     Menu {Button("이름순 정렬"){m.files.sort{$0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending}};Button("선택 항목 빼기"){m.files.removeAll{$0.id==m.selected};m.selected=nil}.disabled(m.selected==nil);Divider();Button("미리보기 초기화"){for i in m.files.indices {m.files[i].proposed=m.diskName(m.files[i].url);m.files[i].normalizeForWindows=false}};Button("목록 비우기"){m.files=[];m.treeRoot=nil}} label:{Label("목록 관리",systemImage:"ellipsis.circle")}.disabled(m.files.isEmpty)
     Button(action:m.undoLast){Label("되돌리기",systemImage:"arrow.uturn.backward")}.disabled(m.undo.isEmpty)
    }.padding(.horizontal,22).padding(.vertical,12)
    Divider()
    ZStack {
     Table(m.files,selection:$m.selected) {TableColumn("현재 이름") {f in Text(m.diskName(f.url)).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle()).onTapGesture(count:2) {editFile(f)}};TableColumn("바뀔 이름") {f in Text(f.proposed).foregroundColor(Array(f.proposed.utf8) == Array(m.diskName(f.url).utf8) ? .primary : .accentColor).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle()).onTapGesture(count:2) {editFile(f)}}}
     if m.files.isEmpty {VStack(spacing:11) {Image(systemName:"doc.on.doc").font(.system(size:30,weight:.light)).foregroundColor(.accentColor);Text("정리할 파일을 추가해 주세요").font(.system(size:14,weight:.semibold));Text("파일을 끌어 놓거나 파일 추가 버튼을 눌러요").font(.system(size:11)).foregroundColor(.secondary);Button("파일 추가",action:m.add).padding(.top,5)}.padding(30)}
    }
   }
   Divider()
   HStack(spacing:14) {
    Button("사용 방법"){helpSheet=true}.buttonStyle(.plain)
    Button("의견 전달하기"){openFeedback()}.buttonStyle(.plain)
    Button("개발자 정보"){developerSheet=true}.buttonStyle(.plain)
    Button("개발자 후원하기"){supportSheet=true}.buttonStyle(.plain)
    Spacer()
    Button {saveSheet=true} label:{Label("이름 변경하기",systemImage:"checkmark")}.buttonStyle(.borderedProminent).disabled(m.files.isEmpty)
   }.font(.system(size:12)).padding(.horizontal,22).padding(.vertical,10).background(Color(nsColor:.controlBackgroundColor).opacity(0.45))
  }.tint(Color(red:0.08,green:0.26,blue:0.88)).background(WindowCloseHandler().frame(width:0,height:0))

 .toolbar {
  ToolbarItemGroup(placement:.automatic) {
   Button(action:chooseFolder) {Label("폴더 살펴보기",systemImage:"folder")}.help("폴더 안의 파일을 펼쳐 보고 선택해요")
   Button(action:m.add) {Label("파일 추가",systemImage:"plus")}.keyboardShortcut("o")
  }
 }
 .overlay { if dragging { RoundedRectangle(cornerRadius: 10).strokeBorder(Color(red:0.08,green:0.26,blue:0.88), style: StrokeStyle(lineWidth: 3, dash: [8, 5])).background(Color(red:0.08,green:0.26,blue:0.88).opacity(0.07)).allowsHitTesting(false) } }
 .onDrop(of: [UTType.fileURL], isTargeted: $dragging) { providers in
   let accepted = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
   for provider in accepted { provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
     let url: URL? = { if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }; if let url = item as? URL { return url }; return nil }()
     if let url = url, url.isFileURL { DispatchQueue.main.async { m.addURLs([url]) } }
   } }
   return !accepted.isEmpty
 }
  .sheet(item:$action) { a in ruleSheet(a) }
 .sheet(item:$editingFile) { item in editFileView(item) }
 .sheet(item:$folderTree) { root in folderTreeView(root) }
 .sheet(isPresented:$saveSheet) { saveView }
 .sheet(isPresented:$feedbackSheet) { feedbackView }
 .sheet(isPresented:$helpSheet) { helpView }
 .sheet(isPresented:$developerSheet) { developerView }
 .sheet(isPresented:$supportSheet) { supportView }
 .alert("처리할 수 없어요",isPresented:Binding(get:{m.error != nil},set:{if !$0 {m.error=nil}})) {Button("확인"){m.error=nil}} message:{Text(m.error ?? "")}
 }
 func editFile(_ item:FileItem) { m.selected=item.id; editedName=item.proposed; editingFile=item }
 func editFileView(_ item:FileItem)->some View {
  VStack(alignment:.leading,spacing:14) {
   Text("이름 개별 수정").font(.headline)
   Text("현재 이름: \(m.diskName(item.url))").font(.caption).foregroundColor(.secondary).textSelection(.enabled)
   TextField("바꿀 이름",text:$editedName).textFieldStyle(.roundedBorder)
   Text("확장자까지 포함해 입력해 주세요.").font(.caption).foregroundColor(.secondary)
   if !m.validFolderName(editedName) {Text("이름을 입력해 주세요. / 와 : 는 사용할 수 없어요.").font(.caption).foregroundColor(.red)}
   HStack {Spacer();Button("취소"){editingFile=nil}.keyboardShortcut(.cancelAction);Button("미리보기에 반영") {
    if let index=m.files.firstIndex(where:{$0.id == item.id}) {m.files[index].proposed=m.files[index].normalizeForWindows ? editedName.precomposedStringWithCanonicalMapping : editedName}
    editingFile=nil
   }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!m.validFolderName(editedName) || m.isParentOfAnotherSelection(item))}
   if m.isParentOfAnotherSelection(item) {Text("안의 항목과 함께 선택한 폴더는 이름을 바꿀 수 없어요.").font(.caption).foregroundColor(.secondary)}
  }.padding(24).frame(width:440)
 }
 func chooseFolder() {
  let panel=NSOpenPanel();panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.allowsMultipleSelection=false;panel.prompt="폴더 열기"
  if panel.runModal() == .OK, let url=panel.url {treeSelection=[];folderTree=FolderNode(url:url,isFolder:true)}
 }
 func folderTreeView(_ root:FolderNode)->some View {
  VStack(alignment:.leading,spacing:12) {
   Text("폴더 살펴보기").font(.headline)
   Text("폴더를 펼쳐 추가할 파일이나 폴더를 선택하세요. 폴더를 선택하면 폴더 자체가 추가됩니다.").font(.system(size:12)).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)
   ScrollView {FolderTreeRow(node:root,selection:$treeSelection).frame(maxWidth:.infinity,alignment:.leading).padding(12)}.frame(minHeight:300,maxHeight:500).background(Color(nsColor:.textBackgroundColor)).overlay(RoundedRectangle(cornerRadius:6).stroke(Color.secondary.opacity(0.2)))
   HStack {Text("\(treeSelection.count)개 선택됨").font(.caption).foregroundColor(.secondary);Spacer();Button("취소"){folderTree=nil};Button("목록에 추가") {let urls=treeSelection.sorted{$0.path.localizedStandardCompare($1.path) == .orderedAscending};m.addURLs(urls);m.treeRoot=root.url;folderTree=nil}.buttonStyle(.borderedProminent).disabled(treeSelection.isEmpty)}
  }.padding(22).frame(width:550,height:490)
 }
 func openFeedback() {
  guard let value=Bundle.main.object(forInfoDictionaryKey:"NamingFeedbackURL") as? String,
        let url=URL(string:value),url.scheme?.lowercased()=="https",url.host?.lowercased()=="github.com" else {feedbackSheet=true;return}
  NSWorkspace.shared.open(url)
 }
 var feedbackView: some View {
  VStack(alignment:.leading,spacing:14) {
   Text("의견 전달하기").font(.headline)
   Text("GitHub 의견 접수를 준비하고 있어요. 저장소가 연결되면 이 버튼에서 의견을 남길 수 있어요.").font(.system(size:12)).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)
   HStack {Spacer();Button("닫기"){feedbackSheet=false}.keyboardShortcut(.cancelAction)}
  }.padding(24).frame(width:380)
 }
 var helpView: some View {
  VStack(alignment:.leading,spacing:16) {
   Text("Naming 사용 방법").font(.headline)
   ScrollView {
    VStack(alignment:.leading,spacing:16) {
     helpStep("1", "파일을 추가해요", "파일을 창에 끌어 놓거나 ‘파일 추가’를 눌러요. ‘폴더 살펴보기’에서는 폴더를 펼쳐 필요한 항목을 고를 수 있어요.")
     helpStep("2", "원하는 작업을 골라요", "‘글자 바꾸기’나 ‘번호 붙이기’를 선택해요. 설정 창에서 설명과 미리보기를 확인하고 ‘미리보기에 반영’을 눌러요. 다른 작업도 이어서 적용할 수 있어요.")
     helpStep("3", "바뀔 이름을 확인해요", "목록에서 현재 이름과 바뀔 이름을 비교해요. 다시 시작하려면 ‘목록 관리 → 미리보기 초기화’를 눌러요.")
     helpStep("4", "저장 방법을 선택해요", "‘이름 변경하기’를 누른 뒤 원본을 바꿀지 사본을 만들지 골라요. 폴더 트리에서 고른 파일의 사본은 선택한 폴더 안에 새 폴더를 만들어 보관해요.")
     helpStep("가", "윈도우로 보낼 때", "‘윈도우용 한글 이름’은 한글 이름을 NFC 형식으로 정리해요. 파일을 옮기는 방식에 따라 형식이 다시 바뀔 수 있고, 이 작업은 자동으로 되돌릴 수 없어요.")
    }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,3)
   }
   HStack {Spacer();Button("닫기"){helpSheet=false}.keyboardShortcut(.cancelAction)}
  }.padding(24).frame(width:500,height:530)
 }
 func helpStep(_ number:String,_ title:String,_ description:String)->some View {
  HStack(alignment:.top,spacing:11) {
   Text(number).font(.system(size:11,weight:.semibold)).foregroundColor(.accentColor).frame(width:23,height:23).background(Color.accentColor.opacity(0.1)).clipShape(Circle())
   VStack(alignment:.leading,spacing:5) {Text(title).font(.system(size:12,weight:.semibold));Text(description).font(.system(size:12)).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)}
  }
 }
 let developerName = "임진수"
 var developerView: some View {
  VStack(alignment:.leading,spacing:16) {
   Text("개발자 정보").font(.headline)
   Text("Naming을 만든 사람").font(.caption).foregroundColor(.secondary)
   Text(developerName).font(.system(size:15,weight:.semibold))
   HStack(spacing:10) {
    Link(destination:URL(string:"https://www.linkedin.com/in/edwardjinsuim/")!) {HStack(spacing:7) {Text("in").font(.system(size:11,weight:.bold)).foregroundColor(.white).frame(width:19,height:19).background(Color(red:0.04,green:0.40,blue:0.76)).clipShape(RoundedRectangle(cornerRadius:3));Text("LinkedIn");Image(systemName:"arrow.up.right").font(.system(size:9,weight:.semibold))}}.help("LinkedIn 프로필 열기")
    Link(destination:URL(string:"https://www.762studio.net/")!) {Label("포트폴리오",systemImage:"arrow.up.right.square")}.help("포트폴리오 사이트 열기")
   }.font(.system(size:12,weight:.medium))
   Divider()
   Text("Naming을 응원하고 싶다면 개발자를 지원할 수 있어요.").font(.system(size:12)).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)
   HStack {Button("개발자 지원하기"){developerSheet=false;DispatchQueue.main.async {supportSheet=true}};Spacer();Button("닫기"){developerSheet=false}.keyboardShortcut(.cancelAction)}
  }.padding(24).frame(width:380)
 }
 var supportView: some View {
  VStack(spacing:14) {
   Text("개발자 지원하기").font(.headline)
   Text("카카오페이로 QR 코드를 스캔해 주세요.").font(.system(size:12)).foregroundColor(.secondary)
   if let url=Bundle.main.url(forResource:"SupportQR",withExtension:"png"), let image=NSImage(contentsOf:url) {
    Image(nsImage:image).resizable().interpolation(.high).scaledToFit().frame(width:300,height:370)
   } else {Text("QR 코드를 불러오지 못했어요.").foregroundColor(.secondary).frame(height:250)}
   Text("송금 금액은 카카오페이에서 직접 입력해 주세요.").font(.caption).foregroundColor(.secondary)
   HStack {Spacer();Button("닫기"){supportSheet=false}.keyboardShortcut(.cancelAction)}
  }.padding(24).frame(width:390)
 }
 var saveView: some View {
  VStack(alignment:.leading,spacing:15) {
   VStack(alignment:.leading,spacing:10) { Text("어떻게 저장할까요?").font(.headline); Text("지난번에 선택한 방법을 기억해요.").font(.caption).foregroundColor(.secondary) }
   Text("파일 처리 방법").font(.system(size:12,weight:.semibold))
   Picker("파일 처리 방법",selection:$copy) { Text("원본을 두고 사본 만들기").tag(true); Text("원본 이름 바로 바꾸기").tag(false) }.pickerStyle(.radioGroup).labelsHidden()
   Text(copy ? "원본은 그대로 두고, 변경한 이름으로 사본을 만들어요." : (folder ? "원본의 이름을 바꾸고 선택한 폴더로 옮겨요." : "원래 위치에서 원본 파일의 이름을 바꿔요.")).font(.caption).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)
   if copy && !folder && m.activeTreeRoot == nil && m.files.contains(where:{$0.normalizeForWindows}) { Text("한글 형식만 바꾸면 원본과 이름이 같아요. 사본은 다른 폴더에 저장하거나 원본 이름 바로 바꾸기를 선택해 주세요.").font(.caption).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true) }
   Divider()
   Text("저장 위치").font(.system(size:12,weight:.semibold))
   if copy, let root=m.activeTreeRoot {
    Text("선택한 폴더 안에 새 폴더를 만들어요.").font(.caption).foregroundColor(.secondary)
    Text(root.path).font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle).help(root.path)
    TextField("새 폴더 이름",text:$outputFolderName).textFieldStyle(.roundedBorder)
    if !m.validFolderName(outputFolderName) {Text("새 폴더 이름을 입력해 주세요. / 와 : 는 사용할 수 없어요.").font(.caption).foregroundColor(.red)}
   } else {
    Picker("저장 위치",selection:$folder) {Text("원래 위치").tag(false);Text("한 폴더에 모으기").tag(true)}.pickerStyle(.radioGroup).labelsHidden()
    if folder {Text("다음 화면에서 저장할 폴더를 선택해요.").font(.caption).foregroundColor(.secondary)}
   }
   HStack {Spacer();Button("취소"){saveSheet=false};Button("계속"){saveSheet=false;DispatchQueue.main.async {m.save(folder:folder,copy:copy,treeFolderName:outputFolderName)}}.buttonStyle(.borderedProminent).disabled(copy && m.activeTreeRoot != nil && !m.validFolderName(outputFolderName))}.padding(.top,4)
  }.padding(24).frame(width:410)
 
 }
 func startAction(_ a:Action) {first = a == .number ? "1" : a == .pad ? "3" : "";second = a == .number ? "2" : "";mode=0;action=a}
 func actionChip(_ a:Action)->some View {Button {startAction(a)} label:{Label(a.rawValue,systemImage:actionIcon(a))}.disabled(m.files.isEmpty)}
 func actionIcon(_ action:Action)->String { switch action { case .replace:return "arrow.left.arrow.right"; case .add:return "text.badge.plus"; case .remove:return "text.badge.minus"; case .digits:return "number"; case .pad:return "textformat.123"; case .number:return "list.number"; case .ext:return "doc.badge.gearshape"; case .korean:return "character.book.closed" } }
 func toolButton(_ title:String,icon:String,action:@escaping ()->Void)->some View { Button(action:action) { HStack(spacing:11) { Image(systemName:icon).font(.system(size:13,weight:.medium)).foregroundColor(.secondary).frame(width:20); Text(title).font(.system(size:12,weight:.medium)); Spacer(minLength:0) }.padding(.horizontal,10).padding(.vertical,9).contentShape(Rectangle()) }.buttonStyle(.plain) }
 func ruleHelp(_ a:Action)->String {
  switch a {
  case .replace: return "찾을 글자를 바꿔요. 바꿀 글자를 비워두면 찾은 글자를 지워요."
  case .add: return "입력한 글자를 파일 이름의 앞이나 뒤에 붙여요."
  case .remove: return "입력한 글자 또는 이름 전체를 지워요. 확장자는 그대로 남아요."
  case .digits: return "파일 이름에서 숫자만 남기거나 숫자를 지워요."
  case .pad: return "이름에 있는 숫자의 앞에 0을 채워요. 예: 자릿수 3 → 1은 001, 12는 012"
  case .number: return "목록 순서대로 번호를 붙여요. 자릿수 3이면 001, 002, 003처럼 표시해요."
  case .ext: return "파일 형식은 그대로 두고 이름 끝의 확장자만 바꿔요."
  case .korean: return "목록에 있는 모든 이름을 윈도우용으로 정리해요. 글자는 같아 보여도 내부 형식이 바뀔 수 있어요. 파일을 옮기는 방법에 따라 다시 나뉠 수 있어요."
  }
 }
 var validNumberSettings: Bool {
  guard let start=Int(first),(0...99999).contains(start),let digits=Int(second),(1...5).contains(digits) else {return false}
  let count=m.files.filter { !m.isParentOfAnotherSelection($0) }.count
  return start <= 99999 - max(0,count - 1)
 }
 func ruleSheet(_ a:Action)->some View {
  VStack(alignment:.leading,spacing:12) {
   VStack(alignment:.leading,spacing:12) { Text(a.rawValue).font(.headline); Text(ruleHelp(a)).font(.system(size:12)).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true) }
   if [.add,.remove,.digits,.number,.ext].contains(a) {
    Picker("방법",selection:$mode) {
     switch a {
     case .add: Text("앞에 추가").tag(0);Text("뒤에 추가").tag(1)
     case .remove: Text("입력한 글자").tag(0);Text("전체 지우기").tag(1)
     case .digits: Text("숫자만 남기기").tag(0);Text("숫자 지우기").tag(1)
     case .number: Text("앞에 붙이기").tag(0);Text("뒤에 붙이기").tag(1)
     case .ext: Text("바꾸기").tag(0);Text("지우기").tag(1)
     default: EmptyView()
     }
    }.pickerStyle(.segmented)
   }
   if [.replace,.add,.pad,.number].contains(a) || (a == .remove && mode == 0) || (a == .ext && mode == 0) {
    let title = a == .replace ? "찾을 글자" : a == .number ? "시작 번호" : a == .pad ? "자릿수" : a == .ext ? "새 확장자" : "글자 입력"
    VStack(alignment:.leading,spacing:5) { Text(title).font(.system(size:11,weight:.medium)).foregroundColor(.secondary); TextField(title,text:$first).textFieldStyle(.roundedBorder) }
   }
   if a == .replace || a == .number {
    let title = a == .replace ? "바꿀 글자" : "자릿수"
    VStack(alignment:.leading,spacing:5) { Text(title).font(.system(size:11,weight:.medium)).foregroundColor(.secondary);TextField(title,text:$second).textFieldStyle(.roundedBorder) }
   }
   Group {
   if a == .pad, !(Int(first).map { (1...5).contains($0) } ?? false) {Text("자릿수는 1부터 5까지 입력해 주세요.").font(.caption).foregroundColor(.red)}
   if a != .korean && m.files.contains(where:{m.isParentOfAnotherSelection($0)}) {Text("안의 항목과 함께 선택한 폴더는 이름을 바꾸지 않아요.").font(.caption).foregroundColor(.secondary)}
   if a == .number {
    Text("번호는 00000부터 99999까지, 자릿수는 최대 5자리예요.").font(.caption).foregroundColor(.secondary)
    if !validNumberSettings {Text("번호가 0부터 99999를 넘지 않도록 하고, 자릿수는 1부터 5까지 입력해 주세요.").font(.caption).foregroundColor(.red)}
   }
   }
   if a == .korean { let changed = m.files.filter { Array($0.proposed.utf8) != Array($0.proposed.precomposedStringWithCanonicalMapping.utf8) }.count; Text("\(changed)개 이름의 한글 형식을 정리해요. 실제 파일에는 이름 변경하기를 누르면 적용돼요.").font(.caption).foregroundColor(.secondary) }
   Divider();HStack {Text("미리보기").font(.caption.weight(.semibold));Spacer();if m.files.count > 4 {Text("처음 4개 항목").font(.caption).foregroundColor(.secondary)}}
   ForEach(Array(m.files.prefix(4).enumerated()),id:\.element.id) {i,f in HStack {Text(f.proposed).lineLimit(1);Image(systemName:"arrow.right").foregroundColor(.secondary);Text(m.proposedName(a,f,i,first,second,mode)).foregroundColor(Color(red:0.08,green:0.26,blue:0.88)).lineLimit(1)}.font(.caption)}
   HStack {Spacer();Button("취소"){action=nil};Button("미리보기에 반영"){for i in m.files.indices {m.files[i].proposed=m.proposedName(a,m.files[i],i,first,second,mode); if a == .korean {m.files[i].normalizeForWindows=true}};m.history.append("\(a.rawValue)을 미리보기에 반영했어요.");action=nil}.buttonStyle(.borderedProminent).disabled((a == .number && !validNumberSettings) || (a == .pad && !(Int(first).map { (1...5).contains($0) } ?? false)))}
  }.padding(24).frame(width:440)
 }

}
extension Action: Identifiable { var id:String {rawValue} }
