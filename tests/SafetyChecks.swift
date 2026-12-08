@main struct TestRun {
 static func check(_ condition:@autoclosure ()->Bool,_ message:String) {if !condition(){fatalError(message)}}
 static func main() throws {
  let fm=FileManager.default;let root=URL(fileURLWithPath:ProcessInfo.processInfo.environment["NAMING_TEST_DIR"]!,isDirectory:true)
  try fm.createDirectory(at:root,withIntermediateDirectories:true)
  let tree=root.appendingPathComponent("원본",isDirectory:true);let sub=tree.appendingPathComponent("자료",isDirectory:true)
  try fm.createDirectory(at:sub,withIntermediateDirectories:true)
  let child=sub.appendingPathComponent("사진.txt");let extra=sub.appendingPathComponent("선택안함.txt")
  fm.createFile(atPath:child.path,contents:Data("selected".utf8));fm.createFile(atPath:extra.path,contents:Data("unselected".utf8))
  let m=Model();m.addURLs([tree,sub,child]);m.treeRoot=tree
  check(m.activeTreeRoot != nil,"tree root missing")
  check(m.isParentOfAnotherSelection(m.files[0]),"root folder not detected")
  check(m.isParentOfAnotherSelection(m.files[1]),"subfolder not detected")
  check(m.proposedName(.add,m.files[1],1,"변경_","",0)==m.files[1].proposed,"parent folder renamed")
  let numbering=m.proposedName(.number,m.files[2],2,"1","3",0)
  check(numbering.hasPrefix("001_"),"skipped parents must not consume numbers")
  m.files[2].proposed="정리.txt"
  m.copyTree(root:tree,folderName:"결과")
  check(m.error == nil,"tree copy failed: \(m.error ?? "")")
  let out=tree.appendingPathComponent("결과/자료/정리.txt")
  check(fm.fileExists(atPath:out.path),"selected file missing")
  check(!fm.fileExists(atPath:tree.appendingPathComponent("결과/자료/선택안함.txt").path),"unselected file copied")
  check(fm.fileExists(atPath:child.path),"original missing")
  m.copyTree(root:tree,folderName:"결과")
  check(m.error != nil,"existing result folder must not be overwritten")
  check((try? Data(contentsOf:out))==Data("selected".utf8),"existing content changed")
  let partial=root.appendingPathComponent("부분",isDirectory:true);try fm.createDirectory(at:partial,withIntermediateDirectories:true)
  let one=partial.appendingPathComponent("a.txt"),two=partial.appendingPathComponent("b.txt")
  fm.createFile(atPath:one.path,contents:Data("one".utf8));fm.createFile(atPath:two.path,contents:Data("two".utf8))
  let p=Model();p.addURLs([one,two]);p.files[0].proposed="renamed.txt";p.files[1].proposed=String(repeating:"x",count:260)+".txt"
  p.save(folder:false,copy:false)
  check(p.error != nil,"partial failure expected")
  check(fm.fileExists(atPath:partial.appendingPathComponent("renamed.txt").path),"completed rename missing")
  check(fm.fileExists(atPath:two.path),"failed source missing")
  check(p.undo.count==1,"undo should retain completed item")
  p.undoLast();check(fm.fileExists(atPath:one.path),"undo failed")
  let u=root.appendingPathComponent("유니코드",isDirectory:true);try fm.createDirectory(at:u,withIntermediateDirectories:true)
  let decomposed="한글.txt".decomposedStringWithCanonicalMapping;fm.createFile(atPath:u.path+"/"+decomposed,contents:Data("nfc".utf8))
  let n=Model();n.addURLs([URL(fileURLWithPath:u.path+"/"+decomposed)]);n.files[0].proposed=n.files[0].proposed.precomposedStringWithCanonicalMapping;n.files[0].normalizeForWindows=true;n.save(folder:false,copy:false)
  check(n.error == nil,"NFC rename failed: \(n.error ?? "")")
  let actual=try fm.contentsOfDirectory(atPath:u.path).first!
  check(Array(actual.utf8)==Array(actual.precomposedStringWithCanonicalMapping.utf8),"NFC format not saved")
  check(m.make(.number,"a.txt",0,"99999","5",0)=="99999_a.txt","max number wrong")
  check(m.make(.number,"a.txt",1,"99999","5",0)=="a.txt","number overflow not stopped")
  let independent=Model();independent.addURLs([sub,child])
  check(independent.validate(independent.files.map{$0.proposed},dest:nil,copying:true) != nil,"nested selection without a single tree root must be rejected")
  let outside=Model();outside.addURLs([sub]);outside.files[0].proposed="별도폴더"
  check(outside.validate(outside.files.map{$0.proposed},dest:sub,copying:true) != nil,"copying directory inside itself must be rejected")
  print("안전 확인 완료: 폴더 구조, 선택 파일, 기존 파일 보호, 부분 실패, 되돌리기, NFC, 번호 제한")
 }
}
