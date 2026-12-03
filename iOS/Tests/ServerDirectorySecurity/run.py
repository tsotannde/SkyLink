#!/usr/bin/env python3
"""Exercise the production scoped-fetch method against a fixture URLSession, preserving cache format."""
from pathlib import Path
import subprocess,tempfile,json
root=Path(__file__).resolve().parents[2]
source=(root/'SkyLink/Managers/ConfigurationManager.swift').read_text()
method='    func fetchServerFromFireBase() async throws'+source.split('    func fetchServerFromFireBase() async throws',1)[1].split('    func loadCachedServers()',1)[0]
url=source.split('private let firebaseURL = "',1)[1].split('"',1)[0]
assert url.endswith('/servers.json')
models='\n'.join((root/'SkyLink/Models'/name).read_text() for name in ['Server.swift','Country.swift','ServerDatabase.swift'])
stubs='''
import Foundation
struct SkyLinkAssets {
    struct Text { static let unknownKey = "Unknown" }
    struct AppKeys { struct UserDefaults { static let cachedServerJSON = "skylink-security-regression-fixture" } }
}
struct AppLoggerManager { static let shared = Self(); func log(_ message: String) {} }
struct URLSession {
    static let shared = Self()
    func data(from url: URL) async throws -> (Data, URLResponse) {
        precondition(url.path == "/servers.json")
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}
'''
test='''
@main struct Test {
    static func main() async throws {
        defer { UserDefaults.standard.removeObject(forKey: SkyLinkAssets.AppKeys.UserDefaults.cachedServerJSON) }
        try await Fetch().fetchServerFromFireBase()
        let data = UserDefaults.standard.data(forKey: SkyLinkAssets.AppKeys.UserDefaults.cachedServerJSON)!
        let cache = try JSONDecoder().decode(ServerDatabase.self, from: data)
        precondition(cache.servers["United States"]?.servers["fixture"]?.name == "Fixture")
        print("PASS: production fetch requests /servers.json and preserves ServerDatabase cache format")
    }
}
'''
fixture={'United States':{'name':'United States','requiresSubscription':False,'servers':{'fixture':{'name':'Fixture','requiresSubscription':False,'capacity':10,'currentCapacity':0,'lastUpdated':'2026-11-05'}}}}
with tempfile.TemporaryDirectory() as temp:
 p=Path(temp);(p/'fixture.json').write_text(json.dumps(fixture));(p/'Test.swift').write_text(stubs+'\n'+models+'\nfinal class Fetch { let firebaseURL = '+json.dumps(url)+'\n'+method+'\n}\n'+test)
 subprocess.run(['xcrun','swiftc','-parse-as-library',str(p/'Test.swift'),'-o',str(p/'check')],check=True)
 subprocess.run([str(p/'check'),str(p/'fixture.json')],check=True)
