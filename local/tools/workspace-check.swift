import Foundation
@main struct WorkspaceChecks{
 static func main()throws{
  let args=CommandLine.arguments,index=args.firstIndex(of:"--workspace")!,root=args[index+1]
  guard ApplySpaceWorkspace.root != root else{fatalError("Demo must refuse an unmarked workspace")}
  let options=ApplySpaceWorkspace.demoNodeOptions(root:root)
  let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/local/bin/node");p.arguments=["--input-type=module","-e","import http from 'node:http';let denied=false;try{const request=http.get('http://127.0.0.1:9');request.on('error',()=>{});request.destroy()}catch(e){denied=/Demo isolation/.test(e.message)};if(!denied)process.exit(2);console.log('PASS networking fence from a path containing spaces')"]
  var env=ProcessInfo.processInfo.environment;env["APPLYSPACE_DEMO"]="1";env["NODE_OPTIONS"]=options;p.environment=env;try p.run();p.waitUntilExit();guard p.terminationStatus==0 else{fatalError("Quoted preload failed")}
  print("PASS Demo refuses unmarked real-workspace paths and initializes a safe preference suite")
 }
}
