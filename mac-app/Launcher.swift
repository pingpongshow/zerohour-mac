// Zero Hour launcher.
// Starts the game when its game files are in place. Otherwise shows a window that copies them from a folder
// or zip the player chooses. Nothing is downloaded.
//
// Command line, for testing: --copy-from <folder or zip>... copies without a window, --check reports whether files are complete.
import AppKit
import Foundation
import UniformTypeIdentifiers

struct GameFile: Codable { let path: String; let size: Int }
struct Failure: LocalizedError { let text: String; init(_ t: String) { text = t }; var errorDescription: String? { text } }

let fm = FileManager.default
let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
let support = home.appendingPathComponent("Library/Application Support/Zero Hour")
let gameFiles = support.appendingPathComponent("Game Files")
let incoming = support.appendingPathComponent("Incoming") // work in progress; becomes gameFiles when complete
let listFile = support.appendingPathComponent("installed.json")
let resources = Bundle.main.resourceURL!

func size(_ u: URL) -> Int? { (try? fm.attributesOfItem(atPath: u.path))?[.size] as? Int }

func isInstalled() -> Bool {
	guard let d = try? Data(contentsOf: listFile), let l = try? JSONDecoder().decode([GameFile].self, from: d), !l.isEmpty else { return false }
	return l.allSatisfy { size(gameFiles.appendingPathComponent($0.path)) == $0.size }
}

// MARK: Starting the game

func copyIfMissing(_ from: URL, _ to: URL) {
	guard !fm.fileExists(atPath: to.path) else { return }
	try? fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
	try? fm.copyItem(at: from, to: to)
}

func startGame() -> Never {
	let userData = home.appendingPathComponent("Library/Application Support/GeneralsX/GeneralsZH")
	// Custom maps: whole folders only, so a map the player changed is never touched.
	let maps = resources.appendingPathComponent("Maps")
	for m in (try? fm.contentsOfDirectory(at: maps, includingPropertiesForKeys: nil)) ?? [] {
		copyIfMissing(m, userData.appendingPathComponent("Maps/" + m.lastPathComponent))
	}
	// First start: use the screen's own size instead of the game's small default.
	let options = userData.appendingPathComponent("Options.ini")
	if !fm.fileExists(atPath: options.path) {
		let b = CGDisplayBounds(CGMainDisplayID())
		try? fm.createDirectory(at: userData, withIntermediateDirectories: true)
		try? "Resolution = \(Int(b.width)) \(Int(b.height))\n".write(to: options, atomically: true, encoding: .ascii)
	}
	let zh = gameFiles.appendingPathComponent("ZeroHour")
	let extra = zh.appendingPathComponent("generalsx.big")
	try? fm.removeItem(at: extra)
	try? fm.copyItem(at: resources.appendingPathComponent("generalsx.big"), to: extra)

	setenv("CNC_GENERALS_ZH_PATH", zh.path + "/", 1)
	setenv("CNC_GENERALS_PATH", gameFiles.appendingPathComponent("Generals").path + "/", 1)
	setenv("CNC_GENERALS_INSTALLPATH", gameFiles.appendingPathComponent("Generals").path + "/", 1)
	setenv("GX_BUNDLE_FONTS", resources.appendingPathComponent("fonts").path, 1)
	setenv("FONTCONFIG_FILE", resources.appendingPathComponent("fontconfig/fonts.conf").path, 1)
	setenv("FONTCONFIG_PATH", resources.appendingPathComponent("fontconfig").path, 1)

	let logs = home.appendingPathComponent("Library/Logs/Zero Hour")
	try? fm.createDirectory(at: logs, withIntermediateDirectories: true)
	let log = logs.appendingPathComponent("game.log"), old = logs.appendingPathComponent("game-previous.log")
	try? fm.removeItem(at: old)
	try? fm.moveItem(at: log, to: old)
	let fd = open(log.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
	if fd >= 0 { dup2(fd, 1); dup2(fd, 2); close(fd) }

	fm.changeCurrentDirectoryPath(zh.path)
	let game = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("GeneralsXZH").path
	var args: [UnsafeMutablePointer<CChar>?] = ([game] + CommandLine.arguments.dropFirst()).map { strdup($0) }
	args.append(nil)
	execv(game, &args)
	fputs("Could not start \(game): \(String(cString: strerror(errno)))\n", stderr)
	exit(1)
}

// MARK: Copying the game files

enum Game: String, CaseIterable {
	case generals = "Generals", zeroHour = "Zero Hour"
	var folder: String { self == .generals ? "Generals" : "ZeroHour" }
	// The files a game can't start without. The first one identifies its folder.
	var needed: [String] {
		self == .generals ? ["ini.big", "w3d.big", "textures.big", "terrain.big", "window.big"]
			: ["inizh.big", "w3dzh.big", "textureszh.big", "terrainzh.big", "windowzh.big"]
	}
}

struct Item { let from: URL; let to: String; let size: Int }

func list(_ dir: URL) -> [URL] { (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey])) ?? [] }
func isFolder(_ u: URL) -> Bool { (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false }

/// Finds the folder holding each game, at most five folders deep. The nearest one wins.
func findGames(in root: URL) -> [Game: URL] {
	var found: [Game: URL] = [:], level = [root]
	for _ in 0...5 {
		var next: [URL] = []
		for dir in level {
			let entries = list(dir)
			let names = Set(entries.map { $0.lastPathComponent.lowercased() })
			for g in Game.allCases where found[g] == nil && names.contains(g.needed[0]) { found[g] = dir }
			next += entries.filter { isFolder($0) && !$0.lastPathComponent.hasPrefix(".") && $0.pathExtension.lowercased() != "app" }
		}
		if found.count == Game.allCases.count || next.isEmpty { break }
		level = next
	}
	return found
}

/// The game archives plus the loose Data and Maps folders; installers, mods' disabled files and the like stay behind.
func items(of g: Game, in dir: URL, shared: Bool) throws -> [Item] {
	var out: [Item] = [], names = Set<String>()
	func add(_ u: URL, _ rel: String) {
		if isFolder(u) { for c in list(u) where !c.lastPathComponent.hasPrefix(".") { add(c, rel + "/" + c.lastPathComponent) } }
		else if let s = size(u.resolvingSymlinksInPath()) { out.append(Item(from: u.resolvingSymlinksInPath(), to: g.folder + "/" + rel, size: s)) }
	}
	for u in list(dir) {
		let n = u.lastPathComponent, l = n.lowercased()
		if l.hasSuffix(".big") && l != "generalsx.big" {
			// Both games in one folder: Zero Hour's own archives end in ZH.
			if shared && l.hasSuffix("zh.big") != (g == .zeroHour) { continue }
			names.insert(l); add(u, n)
		} else if (l == "data" || l == "maps") && isFolder(u) && !(shared && g == .generals) { add(u, n) }
	}
	let missing = g.needed.filter { !names.contains($0) }
	guard missing.isEmpty else { throw Failure("The \(g.rawValue) files in “\(dir.lastPathComponent)” are incomplete. Missing: \(missing.joined(separator: ", ")).") }
	return out
}

func checkSpace(_ need: Int) throws {
	guard let v = try? support.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]), let free = v.volumeAvailableCapacityForImportantUsage else { return }
	if free < Int64(need) + 300_000_000 { throw Failure("Not enough free space: \(ByteCountFormatter.string(fromByteCount: Int64(need) + 300_000_000, countStyle: .file)) needed.") }
}

func run(_ tool: String, _ args: [String]) throws -> (Process, Pipe) {
	let p = Process(), out = Pipe()
	p.executableURL = URL(fileURLWithPath: tool); p.arguments = args
	p.standardInput = FileHandle.nullDevice; p.standardOutput = out; p.standardError = FileHandle.nullDevice
	try p.run()
	return (p, out)
}

func unzip(_ zip: URL, to dir: URL, progress: (String, Double) -> Void) throws {
	let bad = Failure("“\(zip.lastPathComponent)” can't be opened. It may be damaged, incomplete or protected with a password.")
	let (info, out) = try run("/usr/bin/zipinfo", ["-t", zip.path])
	let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self); info.waitUntilExit()
	// "236 files, 2249835171 bytes uncompressed, ..."
	let words = text.split(whereSeparator: { " ,\n".contains($0) })
	guard info.terminationStatus == 0, let b = words.firstIndex(of: "bytes"), b > 0, let total = Int(words[b - 1]), total > 0 else { throw bad }
	try checkSpace(total)
	try fm.createDirectory(at: dir, withIntermediateDirectories: true)
	let (tar, _) = try run("/usr/bin/tar", ["-xf", zip.path, "-C", dir.path])
	while tar.isRunning {
		Thread.sleep(forTimeInterval: 0.3)
		var done = 0
		if let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey]) {
			for case let u as URL in e { done += (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0 }
		}
		progress("Unpacking \(zip.lastPathComponent)…", min(1, Double(done) / Double(total)))
	}
	guard tar.terminationStatus == 0 else { throw bad }
}

/// Copies both games from the chosen folders and zips. The originals are never changed.
func copyGames(from chosen: [URL], progress: (String, Double) -> Void) throws {
	try fm.createDirectory(at: support, withIntermediateDirectories: true)
	try? fm.removeItem(at: incoming)
	defer { try? fm.removeItem(at: incoming) }
	let unpacked = incoming.appendingPathComponent("Unpacked"), ready = incoming.appendingPathComponent("Ready")
	var found: [Game: URL] = [:]
	for (i, u) in chosen.enumerated() {
		var root = u
		if !isFolder(u) {
			root = unpacked.appendingPathComponent(String(i))
			try unzip(u, to: root, progress: progress)
		}
		found.merge(findGames(in: root)) { a, _ in a }
	}
	let absent = Game.allCases.filter { found[$0] == nil }
	guard absent.isEmpty else {
		throw Failure(absent.count == 2 ? "There are no Generals or Zero Hour game files in there."
			: "Found \(found.keys.first!.rawValue), but not \(absent[0].rawValue). Both are needed. Choose a folder that holds both, or select both at once.")
	}
	let shared = found[.generals] == found[.zeroHour]
	let all = try Game.allCases.flatMap { try items(of: $0, in: found[$0]!, shared: shared) }
	let total = all.reduce(0) { $0 + $1.size }
	try checkSpace(all.reduce(0) { $0 + ($1.from.path.hasPrefix(unpacked.resolvingSymlinksInPath().path + "/") ? 0 : $1.size) })
	var done = 0
	for f in all {
		progress("Copying game files…", Double(done) / Double(max(1, total)))
		let to = ready.appendingPathComponent(f.to)
		try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
		if f.from.path.hasPrefix(unpacked.resolvingSymlinksInPath().path + "/") { try fm.moveItem(at: f.from, to: to) } else { try fm.copyItem(at: f.from, to: to) }
		guard size(to) == f.size else { throw Failure("\(f.from.lastPathComponent) didn't copy completely. Try again.") }
		try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: to.path)
		done += f.size
	}
	try? fm.removeItem(at: listFile)
	if fm.fileExists(atPath: gameFiles.path) { try fm.removeItem(at: gameFiles) }
	try fm.moveItem(at: ready, to: gameFiles)
	try JSONEncoder().encode(all.map { GameFile(path: $0.to, size: $0.size) }).write(to: listFile, options: .atomic)
	progress("Copying game files…", 1)
}

// MARK: First-launch window

@MainActor final class SetupWindow: NSObject, NSApplicationDelegate {
	let bar = NSProgressIndicator(), status = NSTextField(wrappingLabelWithString: "")
	let choose = NSButton(title: "Choose Folder or Zip…", target: nil, action: nil), quit = NSButton(title: "Quit", target: nil, action: nil)
	var window: NSWindow!

	func applicationDidFinishLaunching(_ n: Notification) {
		let menu = NSMenu(), item = NSMenuItem(), sub = NSMenu()
		sub.addItem(withTitle: "Quit Zero Hour", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
		item.submenu = sub; menu.addItem(item); NSApp.mainMenu = menu

		let title = NSTextField(labelWithString: "Add your game files"); title.font = .systemFont(ofSize: 17, weight: .semibold)
		let text = NSTextField(wrappingLabelWithString: "Choose the folder or zip with your Command & Conquer Generals and Zero Hour files. "
			+ "If they are separate, select both. They are copied once (about 2.3 GB); your originals stay as they are.")
		text.preferredMaxLayoutWidth = 400; status.preferredMaxLayoutWidth = 400
		bar.isIndeterminate = false; bar.minValue = 0; bar.maxValue = 1; bar.alphaValue = 0
		status.textColor = .secondaryLabelColor
		quit.target = NSApp; quit.action = #selector(NSApplication.terminate(_:)); quit.keyEquivalent = "\u{1b}"
		choose.target = self; choose.action = #selector(pick); choose.keyEquivalent = "\r"
		let space = NSView(); space.setContentHuggingPriority(.init(1), for: .horizontal)
		let buttons = NSStackView(views: [space, quit, choose])
		let icon = NSImageView(image: NSApp.applicationIconImage); icon.setAccessibilityElement(false)
		let column = NSStackView(views: [title, text, bar, status, buttons]); column.orientation = .vertical; column.alignment = .leading; column.spacing = 12
		let all = NSStackView(views: [icon, column]); all.alignment = .top; all.spacing = 18
		all.edgeInsets = NSEdgeInsets(top: 22, left: 22, bottom: 20, right: 22)
		NSLayoutConstraint.activate([icon.widthAnchor.constraint(equalToConstant: 72), icon.heightAnchor.constraint(equalToConstant: 72),
			column.widthAnchor.constraint(equalToConstant: 400)] + [bar, status, buttons, text].map { $0.widthAnchor.constraint(equalTo: column.widthAnchor) }
			+ [status.heightAnchor.constraint(greaterThanOrEqualToConstant: 48), all.bottomAnchor.constraint(greaterThanOrEqualTo: column.bottomAnchor, constant: 20)])
		window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
		window.title = "Zero Hour"; window.contentView = all; window.isReleasedWhenClosed = false
		all.layoutSubtreeIfNeeded() // the wrapped text only knows its height once it has its width
		window.setContentSize(all.fittingSize); window.center(); window.makeKeyAndOrderFront(nil)
		NSApp.activate(ignoringOtherApps: true)
	}
	func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

	@objc func pick() {
		let p = NSOpenPanel()
		p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = true
		p.allowedContentTypes = [.zip, .folder]; p.prompt = "Copy"
		p.message = "Choose the folder or zip with your Generals and Zero Hour files."
		p.beginSheetModal(for: window) { r in if r == .OK { self.copyFiles(p.urls) } }
	}

	func copyFiles(_ chosen: [URL]) {
		choose.isEnabled = false; bar.alphaValue = 1; bar.doubleValue = 0
		status.textColor = .secondaryLabelColor; status.stringValue = "Looking for the game files…"
		Task.detached {
			do {
				try copyGames(from: chosen) { text, part in
					Task { @MainActor in self.bar.doubleValue = part; self.status.stringValue = text }
				}
				await self.finish()
			} catch {
				let text = error.localizedDescription
				await MainActor.run {
					self.bar.alphaValue = 0; self.choose.isEnabled = true
					self.status.textColor = .systemRed; self.status.stringValue = text
				}
			}
		}
	}

	func finish() async {
		// A fresh process, so the game doesn't inherit this window's connection to the system.
		let conf = NSWorkspace.OpenConfiguration(); conf.createsNewApplicationInstance = true
		do { _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: conf); NSApp.terminate(nil) }
		catch { bar.alphaValue = 0; status.stringValue = "The game files are in place. Open Zero Hour again to play." }
	}
}

@main struct Main {
	@MainActor static func main() {
		let args = CommandLine.arguments
		if args.contains("--check") { print(isInstalled() ? "complete" : "incomplete"); exit(isInstalled() ? 0 : 1) }
		if let i = args.firstIndex(of: "--copy-from") {
			do { try copyGames(from: args[(i + 1)...].map { URL(fileURLWithPath: $0) }) { _, _ in }; print("copied"); exit(0) }
			catch { print("failed: " + error.localizedDescription); exit(1) }
		}
		if isInstalled() { startGame() }
		let d = SetupWindow()
		NSApplication.shared.setActivationPolicy(.regular)
		NSApp.delegate = d
		withExtendedLifetime(d) { NSApp.run() } // the app only holds its delegate weakly
	}
}
