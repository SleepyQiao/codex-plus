import Cocoa
import FlutterMacOS
import WebKit

class MainFlutterWindow: NSWindow {
  private static let toolbarCanvasSize = NSSize(width: 660, height: 760)
  private var interactiveRegions: [CGRect] = []
  private var mouseMonitor: Any?
  private var dialogDragMonitor: Any?
  private var statusItem: NSStatusItem?
  private var windowAnchorChannel: FlutterMethodChannel?
  private var statusMenuShowsModelActions = false
  private var statusMenuSkinPackages: [StatusMenuSkinPackage] = []
  private var statusMenuSelectedSkinId: String?
  private var statusMenuChatSkinApplied = false
  private struct PetOverlayScene {
    let catPanel: NSPanel
    let catView: WKWebView
    let mousePanel: NSPanel
    let mouseView: WKWebView
  }
  private struct StatusMenuSkinPackage {
    let id: String
    let name: String
    let swatchColor: String
  }

  private var petOverlayScenes: [PetOverlayScene] = []
  private var fishingPanels: [NSPanel] = []
  private var peekingPanels: [NSPanel] = []
  private var petOverlayGeneration = 0

  override var canBecomeKey: Bool {
    return true
  }

  override var canBecomeMain: Bool {
    return true
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    configureTransparentFlutterView(flutterViewController)
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    configureToolbarWindow()
    RegisterGeneratedPlugins(registry: flutterViewController)
    registerWindowAnchorChannel(controller: flutterViewController)
    registerHitTestChannel(controller: flutterViewController)
    registerCompanyProviderDialogChannel(controller: flutterViewController)
    registerPetOverlayChannel(controller: flutterViewController)
    installMouseMonitor()

    super.awakeFromNib()
    orderOut(nil)
  }

  deinit {
    if let mouseMonitor = mouseMonitor {
      NSEvent.removeMonitor(mouseMonitor)
    }
    endDialogDrag()
  }

  private func configureToolbarWindow() {
    title = "FollowCodex"
    isOpaque = false
    backgroundColor = NSColor.clear
    contentView?.wantsLayer = true
    contentView?.layer?.backgroundColor = NSColor.clear.cgColor
    hasShadow = false
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    styleMask.remove(.titled)
    styleMask.insert(.borderless)
    // The Flutter canvas is larger than the visible toolbar. It must pass
    // through by default until Dart registers the actual interactive regions.
    ignoresMouseEvents = true
    acceptsMouseMovedEvents = true
    setContentSize(Self.toolbarCanvasSize)
    minSize = Self.toolbarCanvasSize
    maxSize = Self.toolbarCanvasSize
  }

  private func configureTransparentFlutterView(_ controller: FlutterViewController) {
    controller.backgroundColor = NSColor.clear
    controller.view.wantsLayer = true
    controller.view.layer?.backgroundColor = NSColor.clear.cgColor
  }

  private func registerWindowAnchorChannel(controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "follow_codex/window_anchor",
      binaryMessenger: controller.engine.binaryMessenger)
    windowAnchorChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "findCodexWindow":
        result(self.findCodexWindowNumber())
      case "hasAnyCodexWindow":
        result(self.hasAnyCodexWindow())
      case "hasAnyCodexProcess":
        result(self.hasAnyCodexProcess())
      case "hasScreenCaptureAccess":
        result(CGPreflightScreenCaptureAccess())
      case "requestScreenCaptureAccess":
        // Never trigger macOS's recording-permission alert from the toolbar.
        // This legacy channel is retained only for compatibility with older
        // Dart builds that may still invoke it.
        result(CGPreflightScreenCaptureAccess())
      case "openScreenCaptureSettings":
        self.openScreenCaptureSettings()
        result(nil)
      case "boundsForWindow":
        let args = call.arguments as? [String: Any]
        let windowNumber = args?["window"] as? Int
        result(self.boundsMap(for: windowNumber))
      case "closeWindow":
        let args = call.arguments as? [String: Any]
        let windowNumber = args?["window"] as? Int
        result(self.closeWindow(number: windowNumber))
      case "terminateWindowProcess":
        let args = call.arguments as? [String: Any]
        let windowNumber = args?["window"] as? Int
        result(self.terminateWindowProcess(number: windowNumber))
      case "terminateChatGPTProcess":
        result(self.terminateChatGPTProcess())
      case "forceTerminateChatGPTProcess":
        result(self.forceTerminateChatGPTProcess())
      case "findCurrentProcessWindow":
        result(self.windowNumber)
      case "moveWindow":
        let args = call.arguments as? [String: Any]
        let left = args?["left"] as? Double ?? 0
        let top = args?["top"] as? Double ?? 0
        self.setFrameTopLeftPoint(self.appKitTopLeftPoint(cgLeft: left, cgTop: top))
        result(nil)
      case "hideWindow":
        self.orderOut(nil)
        result(nil)
      case "hideToStatusItem":
        self.hideToStatusItem()
        result(nil)
      case "updateStatusItemMenu":
        self.updateStatusItemMenu(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "showWindow":
        self.removeStatusItem()
        NSApp.activate(ignoringOtherApps: true)
        self.makeKeyAndOrderFront(nil)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func hideToStatusItem() {
    installStatusItem()
    orderOut(nil)
  }

  private func installStatusItem() {
    guard statusItem == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    if let button = item.button {
      let icon = NSApp.applicationIconImage.copy() as? NSImage
      icon?.size = NSSize(width: 18, height: 18)
      button.image = icon
      button.title = icon == nil ? "FC" : ""
      button.toolTip = "FollowCodex"
    }

    item.menu = makeStatusItemMenu()
    statusItem = item
  }

  private func updateStatusItemMenu(_ args: [String: Any]) {
    statusMenuShowsModelActions = args["showModelActions"] as? Bool ?? false
    statusMenuSelectedSkinId = args["selectedSkinId"] as? String
    statusMenuChatSkinApplied = args["chatSkinApplied"] as? Bool ?? false
    let packages = args["skinPackages"] as? [[String: Any]] ?? []
    statusMenuSkinPackages = packages.compactMap { package in
      guard let id = package["id"] as? String,
            let name = package["name"] as? String else {
        return nil
      }
      let swatchColor = package["swatchColor"] as? String ?? "#64748b"
      return StatusMenuSkinPackage(id: id, name: name, swatchColor: swatchColor)
    }
    statusItem?.menu = makeStatusItemMenu()
  }

  private func makeStatusItemMenu() -> NSMenu {
    let menu = NSMenu()
    addStatusMenuItem(menu, title: "显示工具栏", action: "showToolbar", systemSymbolName: "rectangle.on.rectangle")
    menu.addItem(.separator())
    addStatusMenuItem(menu, title: "Personal GPT", action: "personal", systemSymbolName: "person.crop.circle")
    addStatusMenuItem(menu, title: "Company GPT", action: "company", systemSymbolName: "building.2")
    addStatusMenuItem(menu, title: "Company Accounts", action: "companyAccounts", systemSymbolName: "person.2")
    if statusMenuShowsModelActions {
      menu.addItem(.separator())
      addStatusMenuItem(menu, title: "DeepSeek", action: "deepSeek", systemSymbolName: "sparkles")
      addStatusMenuItem(menu, title: "DeepSeek Models", action: "deepSeekModels", systemSymbolName: "list.bullet.rectangle")
      addStatusMenuItem(menu, title: "GLM", action: "glm", systemSymbolName: "brain")
      addStatusMenuItem(menu, title: "GLM Models", action: "glmModels", systemSymbolName: "list.bullet.rectangle")
      addStatusMenuItem(menu, title: "Qwen", action: "qwen", systemSymbolName: "q.circle")
      addStatusMenuItem(menu, title: "Qwen Models", action: "qwenModels", systemSymbolName: "list.bullet.rectangle")
    }
    menu.addItem(.separator())
    addStatusMenuItem(menu, title: "Hosts", action: "hosts", systemSymbolName: "network")
    addStatusMenuItem(menu, title: "Auto Sync", action: "autoSync", systemSymbolName: "arrow.triangle.2.circlepath")
    addStatusMenuItem(menu, title: "Provider Status", action: "providerStatus", systemSymbolName: "waveform.path.ecg")
    addStatusMenuItem(menu, title: "Pet Hunt", action: "petHunt", systemSymbolName: "scope")
    addStatusMenuItem(menu, title: "Pet Mode", action: "petMode", systemSymbolName: "slider.horizontal.3")
    addStatusTestMenu(menu)
    addStatusSkinMenu(menu)
    addStatusMenuItem(menu, title: "Gateway Log", action: "gatewayLog", systemSymbolName: "doc.text.magnifyingglass")
    menu.addItem(.separator())
    let quitItem = NSMenuItem(
      title: "退出 FollowCodex",
      action: #selector(quitFromStatusItem),
      keyEquivalent: "q")
    quitItem.target = self
    quitItem.image = statusMenuSymbol("power")
    menu.addItem(quitItem)
    return menu
  }

  private func addStatusMenuItem(
    _ menu: NSMenu,
    title: String,
    action: String,
    enabled: Bool = true,
    state: NSControl.StateValue = .off,
    systemSymbolName: String? = nil,
    image: NSImage? = nil
  ) {
    let item = NSMenuItem(
      title: title,
      action: #selector(performStatusItemMenuAction),
      keyEquivalent: "")
    item.target = self
    item.representedObject = action
    item.isEnabled = enabled
    item.state = state
    item.image = image ?? statusMenuSymbol(systemSymbolName)
    menu.addItem(item)
  }

  private func addStatusTestMenu(_ menu: NSMenu) {
    let testItem = NSMenuItem(title: "测试", action: nil, keyEquivalent: "")
    testItem.image = statusMenuSymbol("testtube.2")
    let submenu = NSMenu(title: "测试")
    addStatusMenuItem(
      submenu,
      title: "顶部工具栏",
      action: "testToolbarMenu",
      systemSymbolName: "menubar.rectangle")
    menu.setSubmenu(submenu, for: testItem)
    menu.addItem(testItem)
  }

  private func addStatusSkinMenu(_ menu: NSMenu) {
    let skinItem = NSMenuItem(title: "Codex Skin", action: nil, keyEquivalent: "")
    skinItem.image = statusMenuSymbol("paintpalette")
    let submenu = NSMenu(title: "Codex Skin")
    addStatusMenuItem(
      submenu,
      title: "恢复默认皮肤",
      action: "restoreDefaultChatSkin",
      enabled: statusMenuChatSkinApplied,
      systemSymbolName: "eraser")
    submenu.addItem(.separator())
    if statusMenuSkinPackages.isEmpty {
      addStatusMenuItem(
        submenu,
        title: "未发现皮肤包",
        action: "chatSkinMenu",
        enabled: false,
        systemSymbolName: "folder.badge.questionmark")
    } else {
      for package in statusMenuSkinPackages {
        addStatusMenuItem(
          submenu,
          title: package.name,
          action: "chatSkinPackage:\(package.id)",
          state: package.id == statusMenuSelectedSkinId ? .on : .off,
          image: statusMenuSwatch(package.swatchColor))
      }
    }
    submenu.addItem(.separator())
    addStatusMenuItem(submenu, title: "打开皮肤面板", action: "chatSkinMenu", systemSymbolName: "sidebar.right")
    menu.setSubmenu(submenu, for: skinItem)
    menu.addItem(skinItem)
  }

  private func statusMenuSymbol(_ name: String?) -> NSImage? {
    guard let name = name else { return nil }
    if #available(macOS 11.0, *) {
      let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
      let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(config)
      image?.isTemplate = true
      return image
    }
    return nil
  }

  private func statusMenuSwatch(_ hex: String) -> NSImage? {
    guard let color = colorFromHex(hex) else { return nil }
    let size = NSSize(width: 13, height: 13)
    let image = NSImage(size: size)
    image.lockFocus()
    let rect = NSRect(origin: .zero, size: size)
    NSColor.clear.setFill()
    NSBezierPath(rect: rect).fill()
    let path = NSBezierPath(ovalIn: rect.insetBy(dx: 1.5, dy: 1.5))
    color.setFill()
    path.fill()
    NSColor.separatorColor.setStroke()
    path.lineWidth = 0.8
    path.stroke()
    image.unlockFocus()
    image.isTemplate = false
    return image
  }

  private func colorFromHex(_ hex: String) -> NSColor? {
    var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasPrefix("#") {
      value.removeFirst()
    }
    guard value.count == 6, let intValue = UInt32(value, radix: 16) else {
      return nil
    }
    let red = CGFloat((intValue >> 16) & 0xff) / 255
    let green = CGFloat((intValue >> 8) & 0xff) / 255
    let blue = CGFloat(intValue & 0xff) / 255
    return NSColor(calibratedRed: red, green: green, blue: blue, alpha: 1)
  }

  private func removeStatusItem() {
    guard let item = statusItem else { return }
    NSStatusBar.system.removeStatusItem(item)
    statusItem = nil
  }

  @objc private func showToolbarFromStatusItem() {
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
    windowAnchorChannel?.invokeMethod("showToolbarFromStatusItem", arguments: nil)
  }

  @objc private func performStatusItemMenuAction(_ sender: NSMenuItem) {
    let action = sender.representedObject as? String ?? "showToolbar"
    if action == "showToolbar" {
      showToolbarFromStatusItem()
      return
    }
    windowAnchorChannel?.invokeMethod("statusItemMenuAction", arguments: action)
  }

  @objc private func quitFromStatusItem() {
    removeStatusItem()
    NSApp.terminate(nil)
  }

  private func registerCompanyProviderDialogChannel(controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "follow_codex/company_provider_dialog",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      guard call.method == "show" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      result(self.showCompanyProviderDialog(args: args))
    }
  }

  private func registerPetOverlayChannel(controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "follow_codex/pet_overlay",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "startHunt":
        self.startPetHunt()
        result(nil)
      case "startFishing":
        self.startFishing(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "updateFishing":
        self.updateFishing(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "startPeeking":
        self.startPeeking(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "updatePeeking":
        self.updatePeeking(call.arguments as? [String: Any] ?? [:])
        result(nil)
      case "finishHunt":
        self.finishPetHunt()
        result(nil)
      case "hide":
        self.hidePetHunt()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func startPetHunt() {
    hideFishing()
    hidePeeking()
    petOverlayGeneration += 1
    if petOverlayScenes.isEmpty {
      for screen in NSScreen.screens {
        let seed = UInt32.random(in: .min ... .max)
        let cat = makePetOverlayPanel(screen: screen, role: "cat", seed: seed)
        let mouse = makePetOverlayPanel(screen: screen, role: "mouse", seed: seed)
        petOverlayScenes.append(
          PetOverlayScene(
            catPanel: cat.panel,
            catView: cat.view,
            mousePanel: mouse.panel,
            mouseView: mouse.view))
      }
      return
    }
    for scene in petOverlayScenes {
      scene.catView.evaluateJavaScript("window.startHunt && window.startHunt()")
      scene.mouseView.evaluateJavaScript("window.startHunt && window.startHunt()")
      scene.catPanel.orderFrontRegardless()
      scene.mousePanel.orderFrontRegardless()
    }
  }

  private func finishPetHunt() {
    if !peekingPanels.isEmpty {
      let generation = petOverlayGeneration
      for panel in peekingPanels {
        (panel.contentView as? WKWebView)?.evaluateJavaScript("window.finishPeeking && window.finishPeeking()")
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) { [weak self] in
        guard let self = self, self.petOverlayGeneration == generation else { return }
        self.hidePetHunt()
      }
      return
    }
    if !fishingPanels.isEmpty {
      let generation = petOverlayGeneration
      for panel in fishingPanels {
        (panel.contentView as? WKWebView)?.evaluateJavaScript("window.finishFishing && window.finishFishing()")
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 2.7) { [weak self] in
        guard let self = self, self.petOverlayGeneration == generation else { return }
        self.hidePetHunt()
      }
      return
    }
    guard !petOverlayScenes.isEmpty else { return }
    let generation = petOverlayGeneration
    for scene in petOverlayScenes {
      scene.catView.evaluateJavaScript("window.finishHunt && window.finishHunt()")
      scene.mouseView.evaluateJavaScript("window.finishHunt && window.finishHunt()")
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
      guard let self = self, self.petOverlayGeneration == generation else { return }
      self.hidePetHunt()
    }
  }

  private func hidePetHunt() {
    petOverlayGeneration += 1
    for scene in petOverlayScenes {
      scene.catPanel.orderOut(nil)
      scene.catPanel.close()
      scene.mousePanel.orderOut(nil)
      scene.mousePanel.close()
    }
    petOverlayScenes.removeAll()
    hideFishing()
    hidePeeking()
  }

  private func hideFishing() {
    for panel in fishingPanels {
      panel.orderOut(nil)
      panel.close()
    }
    fishingPanels.removeAll()
  }

  private func startFishing(_ args: [String: Any]) {
    hidePetHunt()
    petOverlayGeneration += 1
    guard let placement = fishingPlacement(args: args) else { return }
    showFishing(placement)
  }

  private func updateFishing(_ args: [String: Any]) {
    guard let placement = fishingPlacement(args: args), !fishingPanels.isEmpty else { return }
    if fishingPanels.contains(where: { $0.screen != placement.screen }) {
      hideFishing()
      showFishing(placement)
      return
    }
    let script = "window.updateFishing && window.updateFishing({catX: \(placement.catX), catY: \(placement.catY), targetX: \(placement.targetX), targetY: \(placement.targetY)})"
    for panel in fishingPanels {
      (panel.contentView as? WKWebView)?.evaluateJavaScript(script)
    }
  }

  private func showFishing(_ placement: FishingPlacement) {
    let screen = placement.screen
    let panel = NSPanel(
      contentRect: screen.frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .screenSaver
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    panel.ignoresMouseEvents = true
    let view = WKWebView(frame: NSRect(origin: .zero, size: screen.frame.size), configuration: WKWebViewConfiguration())
    view.setValue(false, forKey: "drawsBackground")
    view.loadHTMLString(
      fishingOverlayHtml(
        catX: placement.catX,
        catY: placement.catY,
        targetX: placement.targetX,
        targetY: placement.targetY),
      baseURL: nil)
    panel.contentView = view
    panel.orderFrontRegardless()
    fishingPanels = [panel]
  }

  private struct PeekingPlacement {
    let screen: NSScreen
    let edgeX: Double
    let topY: Double
  }

  private func startPeeking(_ args: [String: Any]) {
    hidePetHunt()
    petOverlayGeneration += 1
    guard let placement = peekingPlacement(args: args) else { return }
    showPeeking(placement)
  }

  private func updatePeeking(_ args: [String: Any]) {
    guard let placement = peekingPlacement(args: args), !peekingPanels.isEmpty else { return }
    if peekingPanels.contains(where: { $0.screen != placement.screen }) {
      hidePeeking()
      showPeeking(placement)
      return
    }
    let script = "window.updatePeeking && window.updatePeeking({edgeX: \(placement.edgeX), topY: \(placement.topY)})"
    for panel in peekingPanels {
      (panel.contentView as? WKWebView)?.evaluateJavaScript(script)
    }
  }

  private func hidePeeking() {
    for panel in peekingPanels {
      panel.orderOut(nil)
      panel.close()
    }
    peekingPanels.removeAll()
  }

  private func showPeeking(_ placement: PeekingPlacement) {
    let screen = placement.screen
    let panel = NSPanel(
      contentRect: screen.frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .screenSaver
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    panel.ignoresMouseEvents = true
    let view = WKWebView(frame: NSRect(origin: .zero, size: screen.frame.size), configuration: WKWebViewConfiguration())
    view.setValue(false, forKey: "drawsBackground")
    view.loadHTMLString(
      peekingOverlayHtml(edgeX: placement.edgeX, topY: placement.topY),
      baseURL: nil)
    panel.contentView = view
    panel.orderFrontRegardless()
    peekingPanels = [panel]
  }

  private func peekingPlacement(args: [String: Any]) -> PeekingPlacement? {
    guard let left = args["targetLeft"] as? Double,
          let top = args["targetTop"] as? Double,
          let right = args["targetRight"] as? Double,
          let bottom = args["targetBottom"] as? Double else {
      return nil
    }
    let center = CGPoint(x: (left + right) / 2, y: (top + bottom) / 2)
    guard let screen = screen(containingCgPoint: center) else { return nil }
    let target = cssRect(
      cgLeft: left,
      cgTop: top,
      cgRight: right,
      cgBottom: bottom,
      on: screen)
    let visible = cssVisibleFrame(for: screen)
    let edgeX = clamp(target.maxX, min: visible.minX + 1, max: visible.maxX - 1)
    let topY = clamp(target.maxY - 214, min: visible.minY + 8, max: visible.maxY - 222)
    return PeekingPlacement(screen: screen, edgeX: edgeX, topY: topY)
  }

  private func peekingOverlayHtml(edgeX: Double, topY: Double) -> String {
    let idleCat = petImageDataUri(named: "cat-peeking")
    let heartFrames = (1 ... 10).map {
      petImageDataUri(
        named: String(format: "cat-peeking-v2/cat-peeking-v2-%02d", $0))
    }
    let heartFrameLiterals = heartFrames.map { "'\($0)'" }.joined(separator: ",")
    return """
<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:transparent;pointer-events:none}#reveal{position:absolute;width:210px;height:222px;overflow:hidden}#cat{display:block;position:absolute;left:0;top:0;width:320px;height:auto;transform:translateX(-154px);opacity:0;filter:drop-shadow(0 4px 4px rgba(0,0,0,.24));transition:transform 1.05s cubic-bezier(.2,.82,.2,1),opacity .4s ease-out;will-change:transform,opacity}.visible #cat{transform:translateX(0);opacity:1}.hiding #cat{transform:translateX(-154px);opacity:0;transition:transform .98s cubic-bezier(.55,0,.8,.25),opacity .38s ease-in}
</style></head><body><div id="reveal"><img id="cat" src="\(idleCat)"></div><script>
const reveal=document.getElementById('reveal'),cat=document.getElementById('cat'),idle='\(idleCat)',thinkingFrames=[\(heartFrameLiterals)];for(const source of thinkingFrames){const image=new Image();image.src=source}let finished=false,thinkingTimer,frameTimer,frameIndex=0;function setPosition(next){reveal.style.left=`${Number(next.edgeX)-41}px`;reveal.style.top=`${Number(next.topY)}px`}function startThinking(){if(finished)return;frameIndex=0;cat.src=thinkingFrames[frameIndex];frameTimer=setInterval(()=>{frameIndex=(frameIndex+1)%thinkingFrames.length;cat.src=thinkingFrames[frameIndex]},180)}function stopThinking(){clearInterval(frameTimer);cat.src=idle}setPosition({edgeX:\(edgeX),topY:\(topY)});requestAnimationFrame(()=>document.body.classList.add('visible'));thinkingTimer=setTimeout(startThinking,1050);window.updatePeeking=next=>{if(!finished)setPosition(next)};window.finishPeeking=()=>{if(finished)return;finished=true;clearTimeout(thinkingTimer);stopThinking();document.body.classList.remove('visible');document.body.classList.add('hiding')};
</script></body></html>
"""
  }

  private struct FishingPlacement {
    let screen: NSScreen
    let catX: Double
    let catY: Double
    let targetX: Double
    let targetY: Double
  }

  private func fishingPlacement(args: [String: Any]) -> FishingPlacement? {
    guard let targetX = args["targetX"] as? Double,
          let targetY = args["targetY"] as? Double,
          let toolbarLeft = args["toolbarLeft"] as? Double,
          let toolbarTop = args["toolbarTop"] as? Double,
          let toolbarRight = args["toolbarRight"] as? Double,
          let toolbarBottom = args["toolbarBottom"] as? Double else {
      return nil
    }
    guard let screen = screen(containingCgPoint: CGPoint(x: targetX, y: targetY)) else {
      return nil
    }

    let target = cssPoint(cgPoint: CGPoint(x: targetX, y: targetY), on: screen)
    let toolbar = cssRect(
      cgLeft: toolbarLeft,
      cgTop: toolbarTop,
      cgRight: toolbarRight,
      cgBottom: toolbarBottom,
      on: screen)
    let visible = cssVisibleFrame(for: screen)
    let catWidth = 96.0
    let catFootOffset = 86.0
    let gap = 6.0
    let catX = clamp(
      toolbar.midX - catWidth / 2 - CGFloat(15),
      min: visible.minX,
      max: visible.maxX - catWidth)
    let catY = Swift.max(visible.minY, toolbar.minY - gap - catFootOffset)

    return FishingPlacement(
      screen: screen,
      catX: catX,
      catY: catY,
      targetX: target.x,
      targetY: target.y)
  }

  // CG window bounds use a desktop-wide, top-left origin; the WebView uses a
  // top-left origin inside one NSScreen. Normalize all fishing coordinates here.
  private func screen(containingCgPoint point: CGPoint) -> NSScreen? {
    let desktopTop = NSScreen.screens.map { $0.frame.maxY }.max() ?? 0
    return NSScreen.screens.first { screen in
      let top = desktopTop - screen.frame.maxY
      let rect = CGRect(x: screen.frame.minX, y: top, width: screen.frame.width, height: screen.frame.height)
      return rect.contains(point)
    }
  }

  private func cssPoint(cgPoint point: CGPoint, on screen: NSScreen) -> CGPoint {
    let desktopTop = NSScreen.screens.map { $0.frame.maxY }.max() ?? 0
    let screenTop = desktopTop - screen.frame.maxY
    return CGPoint(x: point.x - screen.frame.minX, y: point.y - screenTop)
  }

  private func cssRect(
    cgLeft: Double,
    cgTop: Double,
    cgRight: Double,
    cgBottom: Double,
    on screen: NSScreen
  ) -> CGRect {
    let topLeft = cssPoint(cgPoint: CGPoint(x: cgLeft, y: cgTop), on: screen)
    let bottomRight = cssPoint(cgPoint: CGPoint(x: cgRight, y: cgBottom), on: screen)
    return CGRect(
      x: min(topLeft.x, bottomRight.x),
      y: min(topLeft.y, bottomRight.y),
      width: abs(bottomRight.x - topLeft.x),
      height: abs(bottomRight.y - topLeft.y))
  }

  private func cssVisibleFrame(for screen: NSScreen) -> CGRect {
    let visible = screen.visibleFrame
    return CGRect(
      x: visible.minX - screen.frame.minX,
      y: screen.frame.maxY - visible.maxY,
      width: visible.width,
      height: visible.height)
  }

  private func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
    guard upper > lower else { return lower }
    return Swift.max(lower, Swift.min(upper, value))
  }

  private func fishingOverlayHtml(catX: Double, catY: Double, targetX: Double, targetY: Double) -> String {
    let cat = petImageDataUri(named: "cat-fishing")
    let shark = petImageDataUri(named: "fishing-shark")
    return """
<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:transparent;pointer-events:none}.fade{opacity:0;transition:opacity .42s ease-out}#cat{position:absolute;width:96px;filter:drop-shadow(0 4px 3px rgba(0,0,0,.3))}#rod-tip{position:absolute;z-index:2;width:96px;clip-path:polygon(0 0,34% 0,56% 63%,42% 72%,0 12%);transform-origin:47px 58px;will-change:transform}#line{position:absolute;inset:0;width:100%;height:100%;overflow:visible;z-index:1}#line path{fill:none;stroke:#efe7cf;stroke-width:1.4;stroke-linecap:round;filter:drop-shadow(0 1px 1px rgba(0,0,0,.28))}#bobber{position:absolute;z-index:3;width:15px;height:22px;border-radius:9px 9px 7px 7px;background:linear-gradient(#f7f0e3 0 45%,#e85b4f 46%);box-shadow:0 2px 4px rgba(0,0,0,.3);transform:translate(-50%,-50%)}.ripple{position:absolute;z-index:2;width:20px;height:9px;border:1.5px solid rgba(118,205,232,.9);border-radius:50%;transform:translate(-50%,-50%) scale(.2);animation:ripple 1.25s ease-out infinite}.ripple.two{animation-delay:.42s}.ripple.three{animation-delay:.84s}@keyframes ripple{0%{opacity:.9;transform:translate(-50%,-50%) scale(.2)}100%{opacity:0;transform:translate(-50%,-50%) scale(4.4)}}#shark{position:absolute;z-index:4;width:82px;opacity:0;transform:translate(-50%,-50%);will-change:transform,opacity;filter:drop-shadow(0 5px 4px rgba(0,0,0,.26))}
</style></head><body><img id="cat" src="\(cat)"><img id="rod-tip" src="\(cat)"><svg id="line"><path id="path"/></svg><div id="bobber"></div><div class="ripple"></div><div class="ripple two"></div><div class="ripple three"></div><img id="shark" src="\(shark)"><script>
const cat=document.getElementById('cat'),rodTipLayer=document.getElementById('rod-tip'),path=document.getElementById('path'),bobber=document.getElementById('bobber'),shark=document.getElementById('shark'),ripples=[...document.querySelectorAll('.ripple')];
const bobberHeight=22,rodTip={x:3,y:7},rodGrip={x:47,y:58};
let catPos={x:\(catX),y:\(catY)},catGoal={...catPos},targetPos={x:\(targetX),y:\(targetY)},targetGoal={...targetPos};
let finishing=false,finished=false,catchStartedAt=-1;
const easeToward=(value,goal)=>value+(goal-value)*.28;
function linePoint(t,rod,bend,bobberTop){const u=1-t;return{x:u*u*rod.x+2*u*t*bend.x+t*t*bobberTop.x,y:u*u*rod.y+2*u*t*bend.y+t*t*bobberTop.y}}
function lineTangent(t,rod,bend,bobberTop){return{x:2*(1-t)*(bend.x-rod.x)+2*t*(bobberTop.x-bend.x),y:2*(1-t)*(bend.y-rod.y)+2*t*(bobberTop.y-bend.y)}}
function render(now){
  catPos={x:easeToward(catPos.x,catGoal.x),y:easeToward(catPos.y,catGoal.y)};
  targetPos={x:easeToward(targetPos.x,targetGoal.x),y:easeToward(targetPos.y,targetGoal.y)};
  const cast=Math.min(1,now/700),ease=1-Math.pow(1-cast,3);
  const wobble=cast<1?0:Math.sin(now/150)*1.1+Math.sin(now/470)*.35,angle=wobble*Math.PI/180;
  const tipX=rodGrip.x+(rodTip.x-rodGrip.x)*Math.cos(angle)-(rodTip.y-rodGrip.y)*Math.sin(angle);
  const tipY=rodGrip.y+(rodTip.x-rodGrip.x)*Math.sin(angle)+(rodTip.y-rodGrip.y)*Math.cos(angle);
  cat.style.left=`${catPos.x}px`;cat.style.top=`${catPos.y}px`;
  rodTipLayer.style.left=`${catPos.x}px`;rodTipLayer.style.top=`${catPos.y}px`;rodTipLayer.style.transform=`rotate(${wobble}deg)`;
  const float=cast<1?0:Math.sin(now/430)*6;
  const end={x:catPos.x+(targetPos.x-catPos.x)*ease,y:catPos.y+(targetPos.y-catPos.y)*ease+float};
  const rod={x:catPos.x+tipX,y:catPos.y+tipY},bobberTop={x:end.x,y:end.y-bobberHeight/2};
  const span=Math.hypot(bobberTop.x-rod.x,bobberTop.y-rod.y),lineSag=Math.max(26,Math.min(86,span*.14+14));
  const bend={x:(rod.x+bobberTop.x)/2,y:Math.max(rod.y,bobberTop.y)+lineSag*2};
  let lineEnd=bobberTop,lineBend=bend;
  bobber.style.left=`${end.x}px`;bobber.style.top=`${end.y}px`;
  for(const ripple of ripples){ripple.style.left=`${end.x}px`;ripple.style.top=`${end.y+8}px`;}
  if(finishing){
    const elapsed=now-catchStartedAt,sink=Math.min(1,elapsed/260),sharkElapsed=Math.max(0,elapsed-220),progress=Math.min(1,sharkElapsed/1750),pathT=1-progress;
    bobber.style.opacity=`${1-sink}`;bobber.style.transform=`translate(-50%,${-50+sink*120}%)`;
    for(const ripple of ripples){ripple.style.opacity=`${1-sink}`;}
    const point=linePoint(pathT,rod,bend,bobberTop),tangent=lineTangent(pathT,rod,bend,bobberTop);
    lineEnd=point;
    const remainingSpan=Math.hypot(lineEnd.x-rod.x,lineEnd.y-rod.y),pullSag=Math.max(12,Math.min(lineSag,remainingSpan*.18+10));
    lineBend={x:(rod.x+lineEnd.x)/2,y:Math.max(rod.y,lineEnd.y)+pullSag*2};
    const direction=Math.atan2(-tangent.y,-tangent.x)*180/Math.PI,tailSway=Math.sin(progress*Math.PI*6)*7,facingRight=Math.cos(direction*Math.PI/180)>=0,mouthBase=facingRight?0:180,rawTilt=((direction-mouthBase+540)%360)-180,sharkRotation=Math.max(-65,Math.min(65,rawTilt))+tailSway,mouthHeading=mouthBase+sharkRotation,sharkFlip=facingRight?-1:1,mouthOffset=41,mouthRadians=mouthHeading*Math.PI/180;
    const sharkCenter={x:point.x-Math.cos(mouthRadians)*mouthOffset,y:point.y-Math.sin(mouthRadians)*mouthOffset};
    shark.style.left=`${sharkCenter.x}px`;shark.style.top=`${sharkCenter.y}px`;shark.style.opacity=`${Math.min(1,sharkElapsed/120)}`;
    shark.style.transform=`translate(-50%,-50%) rotate(${sharkRotation}deg) scaleX(${sharkFlip})`;
    if(elapsed>=2220){document.body.classList.add('fade');finished=true;}
  }else{bobber.style.opacity='1';bobber.style.transform='translate(-50%,-50%)';for(const ripple of ripples){ripple.style.opacity='';}shark.style.opacity='0';}
  path.setAttribute('d',`M ${rod.x} ${rod.y} Q ${lineBend.x} ${lineBend.y} ${lineEnd.x} ${lineEnd.y}`);
  if(!finished)requestAnimationFrame(render);
}
requestAnimationFrame(render);
window.updateFishing=next=>{if(finishing)return;catGoal={x:Number(next.catX),y:Number(next.catY)};targetGoal={x:Number(next.targetX),y:Number(next.targetY)}};
window.finishFishing=()=>{if(finishing)return;finishing=true;catchStartedAt=performance.now()};
</script></body></html>
"""
  }

  private func makePetOverlayPanel(
    screen: NSScreen,
    role: String,
    seed: UInt32
  ) -> (panel: NSPanel, view: WKWebView) {
    let panel = NSPanel(
      contentRect: screen.frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .screenSaver
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    panel.ignoresMouseEvents = true

    let configuration = WKWebViewConfiguration()
    let depthHandler = PetOverlayDepthMessageHandler { [weak panel] depth in
      DispatchQueue.main.async { [weak panel] in
        guard let panel = panel else { return }
        let level: NSWindow.Level = depth == "hidden" ? .normal : .screenSaver
        guard panel.level != level else { return }
        panel.level = level
        if depth != "hidden" {
          panel.orderFrontRegardless()
        }
      }
    }
    configuration.userContentController.add(depthHandler, name: "petDepth")
    let view = WKWebView(
      frame: NSRect(origin: .zero, size: screen.frame.size),
      configuration: configuration)
    view.setValue(false, forKey: "drawsBackground")
    view.loadHTMLString(petOverlayHtml(role: role, seed: seed), baseURL: nil)
    panel.contentView = view
    panel.orderFrontRegardless()
    return (panel, view)
  }

  private func petOverlayHtml(role: String, seed: UInt32) -> String {
    let catFrames = petImageDataUris(prefix: "cat-run")
    let mouseFrames = petImageDataUris(prefix: "mouse-run")
    let catChase = petImageDataUri(named: "cat-chase")
    let mouseStartle = petImageDataUri(named: "mouse-startle")
    let mouseCaught = petImageDataUri(named: "mouse-caught")
    return """
<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:transparent;pointer-events:none}
#cat,#mouse{position:absolute;will-change:transform;transform-origin:center;user-select:none;filter:drop-shadow(0 6px 4px rgba(0,0,0,.28))}
#cat{width:180px;height:auto}#mouse{width:82px;height:auto;filter:drop-shadow(0 4px 3px rgba(0,0,0,.25))}
#spark{position:absolute;width:74px;height:74px;border:5px solid #ffd36a;border-radius:50%;opacity:0;transform:scale(.2);box-shadow:0 0 24px #ffd36a}
body[data-role="cat"] #mouse,body[data-role="mouse"] #cat,body[data-role="mouse"] #spark{display:none}
.vanish{opacity:0;transition:opacity .45s ease-out}
</style></head><body data-role="\(role)"><img id="cat"><img id="mouse"><div id="spark"></div><script>
const cat=document.getElementById('cat'), mouse=document.getElementById('mouse'), spark=document.getElementById('spark');
const catFrames=[\(catFrames.map { "\"\($0)\"" }.joined(separator: ","))], mouseFrames=[\(mouseFrames.map { "\"\($0)\"" }.joined(separator: ","))];
const catChase="\(catChase)", mouseStartle="\(mouseStartle)", mouseCaught="\(mouseCaught)";
const overlayRole='\(role)';
let randomState=(\(seed)>>>0)||1;
const random=()=>{randomState=(Math.imul(randomState,1664525)+1013904223)>>>0;return randomState/4294967296;};
let active=true, finishing=false, loopRunning=false, mouseMode='scurry', catMode='observe';
let segment=0, mouseFrom, mouseTo, mousePos, mouseRouteIndex=0, mouseRouteDirection=1, mousePauseUntil=0;
let catPos, catPounceFrom, catPounceTo, catPounceStart=0, catObserveUntil=0, nextPounceAt=0;
let mouseDepth='foreground', catDepth='foreground', mouseDiveUntil=0, mouseNextDiveAt=0, catHiddenUntil=0, reportedDepth='foreground';
let finishStart=0, finishMouseStart, finishCatStart, finishCatApproach, finishCatCatch;
let catFrame=-1, mouseFrame=-1, mouseFacing=1, catFacing=1, mouseAngle=0, mouseTargetAngle=0, catAngle=0, finishAngle=0;
const edgeInset=104;
const captureAnchors={catPawRight:193,catPawLeft:57,catPawY:103,mouseBodyLeft:6,mouseBodyRight:69,mouseBodyY:42,overlap:2};
const clamp=(value,min,max)=>Math.max(min,Math.min(max,value));
const edgePath=()=>{const left=edgeInset,right=Math.max(left,innerWidth-edgeInset),top=edgeInset,bottom=Math.max(top,innerHeight-edgeInset),midX=(left+right)/2,midY=(top+bottom)/2;return[{x:left,y:top},{x:midX,y:top},{x:right,y:top},{x:right,y:midY},{x:right,y:bottom},{x:midX,y:bottom},{x:left,y:bottom},{x:left,y:midY}];};
const edgeAngle=(from,to)=>{const right=innerWidth-edgeInset,bottom=innerHeight-edgeInset;if(Math.abs(from.y-edgeInset)<3&&Math.abs(to.y-edgeInset)<3)return 180;if(Math.abs(from.x-right)<3&&Math.abs(to.x-right)<3)return -90;if(Math.abs(from.y-bottom)<3&&Math.abs(to.y-bottom)<3)return 0;if(Math.abs(from.x-edgeInset)<3&&Math.abs(to.x-edgeInset)<3)return 90;return 0;};
const edgeOrientation=(from,to)=>{const angle=edgeAngle(from,to),heading=angle===0?{x:1,y:0}:angle===90?{x:0,y:1}:angle===180?{x:-1,y:0}:{x:0,y:-1},travel=direction(from,to);return{angle,facing:travel.x*heading.x+travel.y*heading.y>=0?1:-1};};
const turnAngle=(current,target,amount)=>{const delta=((target-current+540)%360)-180;return current+delta*amount;};
const copy=p=>({x:p.x,y:p.y});
const distance=(a,b)=>Math.hypot(a.x-b.x,a.y-b.y);
const direction=(from,to)=>{const d=distance(from,to)||1;return{x:(to.x-from.x)/d,y:(to.y-from.y)/d};};
const moveTowards=(from,to,amount)=>{const d=distance(from,to);if(d<=amount)return copy(to);return{x:from.x+(to.x-from.x)*amount/d,y:from.y+(to.y-from.y)*amount/d};};
const interpolate=(from,to,t)=>({x:from.x+(to.x-from.x)*t,y:from.y+(to.y-from.y)*t});
const runFootAnchor=el=>el===cat?{x:90,y:137}:{x:41,y:62};
const set=(el,p,facing,bob,angle=0)=>{if(finishing){el.style.transformOrigin='center';el.style.transform=`translate(${p.x}px,${p.y+bob}px) rotate(${angle}deg) scaleX(${facing})`;return;}const foot=runFootAnchor(el);el.style.transformOrigin='0 0';el.style.transform=`translate(${p.x}px,${p.y+bob}px) rotate(${angle}deg) scaleX(${facing}) translate(${-foot.x}px,${-foot.y}px)`;};
const reportDepth=(role,depth)=>{if(role!==overlayRole||reportedDepth===depth)return;reportedDepth=depth;const handler=window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.petDepth;if(handler)handler.postMessage(depth);};
function frame(img,frames,index,last){if(index!==last){img.src=frames[index];}return index;}
function newMouseSegment(now){const path=edgePath();mouseRouteIndex=(mouseRouteIndex+mouseRouteDirection+path.length)%path.length;mouseFrom=copy(mousePos||path[mouseRouteIndex]);mouseTo=copy(path[mouseRouteIndex]);if(distance(mouseFrom,mouseTo)<8){mouseRouteIndex=(mouseRouteIndex+mouseRouteDirection+path.length)%path.length;mouseTo=copy(path[mouseRouteIndex]);}const orientation=edgeOrientation(mouseFrom,mouseTo);mouseTargetAngle=orientation.angle;mouseFacing=orientation.facing;catFacing=orientation.facing;segment=now;mouseMode='scurry';if(now>=mouseNextDiveAt&&random()<.35){mouseDepth='hidden';mouseDiveUntil=now+800+random()*1200;mouseNextDiveAt=mouseDiveUntil+2500;}else mouseDepth='foreground';reportDepth('mouse',mouseDepth);}
function resetHunt(now){const path=edgePath();mouseRouteIndex=Math.floor(random()*path.length);mouseRouteDirection=random()<.5?-1:1;mousePos=copy(path[mouseRouteIndex]);mouseFrom=copy(mousePos);mouseTo=copy(mousePos);mousePauseUntil=0;mouseDepth='foreground';catDepth='foreground';mouseNextDiveAt=now+900;catHiddenUntil=0;mouseAngle=0;catAngle=0;reportDepth('mouse',mouseDepth);reportDepth('cat',catDepth);newMouseSegment(now);const trail=direction(mouseFrom,mouseTo);catPos={x:clamp(mousePos.x-trail.x*210,edgeInset,innerWidth-edgeInset),y:clamp(mousePos.y-trail.y*210,edgeInset,innerHeight-edgeInset)};catMode='observe';catObserveUntil=now+520;nextPounceAt=now+2600;}
function scheduleTick(){if(!loopRunning){loopRunning=true;requestAnimationFrame(tick);}}
function tick(now){if(!active){loopRunning=false;return;}if(!mousePos)resetHunt(now);if(mouseDepth==='hidden'&&now>=mouseDiveUntil){mouseDepth='foreground';reportDepth('mouse',mouseDepth);}if(catDepth==='hidden'&&now>=catHiddenUntil){catDepth='foreground';reportDepth('cat',catDepth);}if(mouseMode==='observe'){if(now>=mousePauseUntil)newMouseSegment(now);}else{const travel=distance(mouseFrom,mouseTo);const duration=clamp(travel/0.34,850,2500);const t=Math.min(1,(now-segment)/duration);const ease=t*t*(3-2*t);mousePos={x:mouseFrom.x+(mouseTo.x-mouseFrom.x)*ease,y:mouseFrom.y+(mouseTo.y-mouseFrom.y)*ease};if(t===1){mousePos=copy(mouseTo);if(random()<.28){mouseMode='observe';mousePauseUntil=now+360+random()*520;mouseDepth='foreground';reportDepth('mouse',mouseDepth);}else newMouseSegment(now);}}
const mouseTravel=direction(mouseFrom,mouseTo);
mouseAngle=turnAngle(mouseAngle,mouseTargetAngle,.14);catAngle=turnAngle(catAngle,mouseTargetAngle,.1);
const trailTarget={x:clamp(mousePos.x-mouseTravel.x*185,edgeInset,innerWidth-edgeInset),y:clamp(mousePos.y-mouseTravel.y*185,edgeInset,innerHeight-edgeInset)};
if(catMode==='observe'){catPos=moveTowards(catPos,trailTarget,1.45);if(now>=catObserveUntil)catMode='track';}
else if(catMode==='pounce'){const t=Math.min(1,(now-catPounceStart)/430),ease=1-Math.pow(1-t,3);catPos={x:catPounceFrom.x+(catPounceTo.x-catPounceFrom.x)*ease,y:catPounceFrom.y+(catPounceTo.y-catPounceFrom.y)*ease};if(t===1){catMode='observe';catObserveUntil=now+300;catDepth='hidden';catHiddenUntil=now+600+random()*700;reportDepth('cat',catDepth);}}
else{const trailingProjection=(catPos.x-mousePos.x)*mouseTravel.x+(catPos.y-mousePos.y)*mouseTravel.y;catPos=moveTowards(catPos,trailTarget,trailingProjection>-28?2.8:5.6);if(trailingProjection<=-28&&now>=nextPounceAt&&distance(catPos,mousePos)<265){catMode='pounce';catPounceStart=now;catPounceFrom=copy(catPos);catPounceTo={x:clamp(mousePos.x-mouseTravel.x*28,edgeInset,innerWidth-edgeInset),y:clamp(mousePos.y-mouseTravel.y*28,edgeInset,innerHeight-edgeInset)};catDepth='foreground';reportDepth('cat',catDepth);nextPounceAt=now+3600+random()*2200;}}
catFrame=frame(cat,catFrames,Math.floor(now/(catMode==='pounce'?74:catMode==='track'?108:180))%catFrames.length,catFrame);mouseFrame=frame(mouse,mouseFrames,mouseMode==='observe'?0:Math.floor(now/152)%mouseFrames.length,mouseFrame);
set(mouse,mousePos,mouseFacing,mouseMode==='observe'?Math.sin(now/180)*.45:Math.sin(now/86)*1.25,mouseAngle);set(cat,catPos,catFacing,catMode==='pounce'?Math.sin(now/36)*4:catMode==='track'?Math.sin(now/58)*4.5:Math.sin(now/170)*.7,catAngle);requestAnimationFrame(tick);}
window.startHunt=()=>{active=true;finishing=false;cat.style.transition='';mouse.style.transition='';cat.style.width='';mouse.style.width='';spark.style.opacity='0';spark.style.transform='scale(.2)';document.body.classList.remove('vanish');resetHunt(performance.now());scheduleTick()};
function finishTick(now){if(!finishing)return;const elapsed=now-finishStart,stop=finishMouseStart,retreat={x:clamp(stop.x+mouseFacing*24,edgeInset,innerWidth-edgeInset),y:clamp(stop.y+8,edgeInset,innerHeight-edgeInset)};if(elapsed<250){const t=elapsed/250,ease=1-Math.pow(1-t,3);mouse.src=mouseStartle||mouseFrames[0];mouse.style.width='68px';cat.src=catFrames[Math.floor(now/90)%catFrames.length];cat.style.width='180px';set(mouse,interpolate(stop,retreat,ease),mouseFacing,Math.sin(now/18)*2.4,finishAngle);set(cat,interpolate(finishCatStart,finishCatApproach,ease),catFacing,Math.sin(now/44)*2.5,finishAngle);}else if(elapsed<670){const t=(elapsed-250)/420,ease=1-Math.pow(1-t,3),struggle=Math.sin(t*Math.PI*4)*(1-t)*11;cat.src=catChase||catFrames[0];cat.style.width='250px';mouse.src=t<.58?(mouseStartle||mouseFrames[0]):mouseFrames[Math.floor(now/120)%mouseFrames.length];mouse.style.width='72px';set(mouse,{x:stop.x+mouseFacing*(10+struggle),y:stop.y+Math.sin(t*Math.PI*5)*4},mouseFacing,0,finishAngle);set(cat,interpolate(finishCatApproach,finishCatCatch,ease),catFacing,Math.sin(now/30)*2.4,finishAngle);}else{const t=Math.min(1,(elapsed-670)/900),struggle=Math.sin(t*Math.PI*6)*(1-t)*4;cat.src=catChase||catFrames[0];cat.style.width='250px';mouse.src=mouseCaught||mouseFrames[0];mouse.style.width='76px';set(mouse,{x:stop.x+mouseFacing*(6+struggle),y:stop.y+Math.sin(t*Math.PI*5)*(1-t)*1.8},mouseFacing,0,finishAngle);set(cat,finishCatCatch,catFacing,Math.sin(now/120)*.45,finishAngle);spark.style.left=`${stop.x-34}px`;spark.style.top=`${stop.y-31}px`;spark.style.opacity=`${Math.min(1,t*5)*(1-t*.22)}`;spark.style.transform=`scale(${.72+t*.34})`;}
if(elapsed>1120)document.body.classList.add('vanish');if(elapsed<1630)requestAnimationFrame(finishTick);}
window.finishHunt=()=>{if(finishing)return;finishing=true;mouseDepth='foreground';catDepth='foreground';reportDepth('mouse',mouseDepth);reportDepth('cat',catDepth);active=false;finishMouseStart=copy(mousePos||{x:innerWidth/2,y:innerHeight/2});finishCatStart=copy(catPos||{x:finishMouseStart.x-mouseFacing*190,y:finishMouseStart.y+12});finishCatApproach={x:clamp(finishMouseStart.x-mouseFacing*132,0,innerWidth-180),y:clamp(finishMouseStart.y+16,0,innerHeight-180)};const pawX=mouseFacing>0?captureAnchors.catPawRight:captureAnchors.catPawLeft,bodyX=mouseFacing>0?captureAnchors.mouseBodyLeft:captureAnchors.mouseBodyRight,contactX=mouseFacing>0?finishMouseStart.x+bodyX+captureAnchors.overlap:finishMouseStart.x+bodyX-captureAnchors.overlap;finishCatCatch={x:clamp(contactX-pawX,-80,innerWidth-150),y:clamp(finishMouseStart.y+captureAnchors.mouseBodyY-captureAnchors.catPawY,-80,innerHeight-140)};catFacing=mouseFacing;finishAngle=mouseAngle;spark.style.opacity='0';spark.style.transform='scale(.2)';finishStart=performance.now();requestAnimationFrame(finishTick)};
scheduleTick();
</script></body></html>
"""
  }

  private func petImageDataUris(prefix: String) -> [String] {
    (1...4).map { petImageDataUri(named: "\(prefix)-\($0)") }
  }

  private func petImageDataUri(named name: String) -> String {
    let path = Bundle.main.privateFrameworksURL?
      .appendingPathComponent("App.framework/Resources/flutter_assets/assets/pet/\(name).png")
    guard let path = path, let data = try? Data(contentsOf: path) else { return "" }
    return "data:image/png;base64,\(data.base64EncodedString())"
  }

  private func registerHitTestChannel(controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "follow_codex/hit_test_regions",
      binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      guard call.method == "setRegions" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let list = call.arguments as? [[String: Any]] ?? []
      self.interactiveRegions = list.map { item in
        let x = item["x"] as? Double ?? 0
        let y = item["y"] as? Double ?? 0
        let width = item["width"] as? Double ?? 0
        let height = item["height"] as? Double ?? 0
        return CGRect(x: x, y: y, width: width, height: height)
      }
      self.updateMousePassthrough()
      result(nil)
    }
  }

  private func installMouseMonitor() {
    mouseMonitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
    ) { [weak self] _ in
      self?.updateMousePassthrough()
    }
  }

  override func mouseMoved(with event: NSEvent) {
    updateMousePassthrough()
    super.mouseMoved(with: event)
  }

  private func updateMousePassthrough() {
    guard !interactiveRegions.isEmpty else {
      ignoresMouseEvents = true
      return
    }
    let screenPoint = NSEvent.mouseLocation
    guard frame.contains(screenPoint) else {
      ignoresMouseEvents = true
      return
    }
    let localX = screenPoint.x - frame.minX
    let localY = frame.maxY - screenPoint.y
    let localPoint = CGPoint(x: localX, y: localY)
    let interactive = interactiveRegions.contains { $0.contains(localPoint) }
    ignoresMouseEvents = !interactive
  }

  private func findCodexWindowNumber() -> Int? {
    for info in externalWindows(onScreenOnly: true) {
      guard let ownerPid = info[kCGWindowOwnerPID as String] as? Int,
            ownerPid != ProcessInfo.processInfo.processIdentifier else {
        continue
      }
      if looksLikeChatGPTWindow(info),
         let number = info[kCGWindowNumber as String] as? Int,
         let bounds = windowBounds(info),
         bounds.width >= 420,
         bounds.height >= 320 {
        return number
      }
    }
    return nil
  }

  private func hasAnyCodexWindow() -> Bool {
    for info in externalWindows(onScreenOnly: false) {
      guard let ownerPid = info[kCGWindowOwnerPID as String] as? Int,
            ownerPid != ProcessInfo.processInfo.processIdentifier else {
        continue
      }
      if looksLikeChatGPTWindow(info) {
        return true
      }
    }
    return false
  }

  private func hasAnyCodexProcess() -> Bool {
    return NSWorkspace.shared.runningApplications.contains { app in
      guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
        return false
      }
      return looksLikeChatGPTApplication(app)
    }
  }

  private func openScreenCaptureSettings() {
    let urls = [
      "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
      "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture"
    ]
    for value in urls {
      if let url = URL(string: value), NSWorkspace.shared.open(url) {
        return
      }
    }
    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
  }

  private func boundsMap(for windowNumber: Int?) -> [String: Int]? {
    if windowNumber == self.windowNumber {
      let desktopTop = NSScreen.screens.map { $0.frame.maxY }.max() ?? frame.maxY
      return [
        "left": Int(frame.minX),
        "top": Int(desktopTop - frame.maxY),
        "right": Int(frame.maxX),
        "bottom": Int(desktopTop - frame.minY)
      ]
    }
    guard let windowNumber = windowNumber else {
      return nil
    }
    for info in externalWindows(onScreenOnly: false) {
      if info[kCGWindowNumber as String] as? Int == windowNumber,
         let bounds = windowBounds(info) {
        return [
          "left": Int(bounds.minX),
          "top": Int(bounds.minY),
          "right": Int(bounds.maxX),
          "bottom": Int(bounds.maxY)
        ]
      }
    }
    return nil
  }

  private func closeWindow(number windowNumber: Int?) -> Bool {
    guard let windowNumber = windowNumber else {
      return false
    }
    if windowNumber == self.windowNumber {
      self.performClose(nil)
      return true
    }
    for info in externalWindows(onScreenOnly: false) {
      guard info[kCGWindowNumber as String] as? Int == windowNumber,
            let ownerPid = info[kCGWindowOwnerPID as String] as? Int,
            ownerPid != ProcessInfo.processInfo.processIdentifier,
            let app = NSRunningApplication(processIdentifier: pid_t(ownerPid)) else {
        continue
      }
      return app.terminate()
    }
    return false
  }

  private func terminateWindowProcess(number windowNumber: Int?) -> Bool {
    guard let windowNumber = windowNumber else {
      return false
    }
    if windowNumber == self.windowNumber {
      self.close()
      return true
    }
    for info in externalWindows(onScreenOnly: false) {
      guard info[kCGWindowNumber as String] as? Int == windowNumber,
            let ownerPid = info[kCGWindowOwnerPID as String] as? Int,
            ownerPid != ProcessInfo.processInfo.processIdentifier,
            let app = NSRunningApplication(processIdentifier: pid_t(ownerPid)) else {
        continue
      }
      return app.forceTerminate()
    }
    return false
  }

  private func terminateChatGPTProcess() -> Bool {
    let preferredBundleIdentifiers = [
      "com.openai.codex",
      "com.openai.chat",
      "com.openai.chatgpt",
      "com.lencx.chatgpt"
    ]
    for bundleIdentifier in preferredBundleIdentifiers {
      guard let app = NSWorkspace.shared.runningApplications.first(where: {
        $0.bundleIdentifier?.lowercased() == bundleIdentifier
      }) else {
        continue
      }
      return app.terminate()
    }
    return false
  }

  private func forceTerminateChatGPTProcess() -> Bool {
    let preferredBundleIdentifiers = [
      "com.openai.codex",
      "com.openai.chat",
      "com.openai.chatgpt",
      "com.lencx.chatgpt"
    ]
    for bundleIdentifier in preferredBundleIdentifiers {
      guard let app = NSWorkspace.shared.runningApplications.first(where: {
        $0.bundleIdentifier?.lowercased() == bundleIdentifier
      }) else {
        continue
      }
      return app.forceTerminate()
    }
    return false
  }

  private func externalWindows(onScreenOnly: Bool) -> [[String: Any]] {
    var options: CGWindowListOption = [.excludeDesktopElements]
    if onScreenOnly {
      options.insert(.optionOnScreenOnly)
    } else {
      options.insert(.optionAll)
    }
    let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
    return raw ?? []
  }

  private func windowBounds(_ info: [String: Any]) -> CGRect? {
    guard let dict = info[kCGWindowBounds as String] as? NSDictionary else {
      return nil
    }
    return CGRect(dictionaryRepresentation: dict)
  }

  private func looksLikeChatGPTWindowTitle(_ title: String) -> Bool {
    let normalized = title.lowercased()
    if normalized == "followcodex" || normalized == "follow_codex" {
      return false
    }
    if normalized.contains("google chrome") ||
        normalized.contains("microsoft edge") ||
        normalized.contains("firefox") {
      return false
    }
    return normalized.contains("chatgpt")
  }

  private func looksLikeChatGPTWindow(_ info: [String: Any]) -> Bool {
    let ownerName = info[kCGWindowOwnerName as String] as? String ?? ""
    if ownerName.lowercased() == "chatgpt" {
      return true
    }
    guard let ownerPid = info[kCGWindowOwnerPID as String] as? Int,
          let app = NSRunningApplication(processIdentifier: pid_t(ownerPid)) else {
      return false
    }
    return looksLikeChatGPTApplication(app)
  }

  private func looksLikeChatGPTApplication(_ app: NSRunningApplication) -> Bool {
    let bundleIdentifier = app.bundleIdentifier?.lowercased() ?? ""
    let localizedName = app.localizedName?.lowercased() ?? ""
    let executableName = app.executableURL?.lastPathComponent.lowercased() ?? ""
    let knownBundleIdentifiers: Set<String> = [
      "com.openai.chat",
      "com.openai.chatgpt",
      "com.openai.codex",
      "com.lencx.chatgpt"
    ]
    if knownBundleIdentifiers.contains(bundleIdentifier) {
      return true
    }
    return localizedName == "chatgpt" || executableName == "chatgpt"
  }

  private func appKitTopLeftPoint(cgLeft: Double, cgTop: Double) -> NSPoint {
    let screens = NSScreen.screens
    guard !screens.isEmpty else {
      return NSPoint(x: cgLeft, y: cgTop)
    }

    let desktopTop = screens.map { $0.frame.maxY }.max() ?? 0
    let targetScreen = screens.first { screen in
      let cgScreenTop = desktopTop - screen.frame.maxY
      let cgScreenBottom = cgScreenTop + screen.frame.height
      return cgLeft >= screen.frame.minX &&
          cgLeft <= screen.frame.maxX &&
          cgTop >= cgScreenTop &&
          cgTop <= cgScreenBottom
    } ?? NSScreen.main ?? screens[0]

    let cgScreenTop = desktopTop - targetScreen.frame.maxY
    let yFromScreenTop = cgTop - cgScreenTop
    return NSPoint(x: cgLeft, y: targetScreen.frame.maxY - yFromScreenTop)
  }

  private func styledInputBackground(
    frame: NSRect,
    fill: NSColor,
    border: NSColor
  ) -> NSView {
    let view = NSView(frame: frame)
    view.wantsLayer = true
    view.layer?.cornerRadius = 7
    view.layer?.backgroundColor = fill.cgColor
    view.layer?.borderWidth = 1
    view.layer?.borderColor = border.cgColor
    return view
  }

  private func styleDialogButton(
    _ button: NSButton,
    background: NSColor,
    text: NSColor,
    border: NSColor
  ) {
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.cornerRadius = 7
    button.layer?.backgroundColor = background.cgColor
    button.layer?.borderWidth = 1
    button.layer?.borderColor = border.cgColor
    button.attributedTitle = NSAttributedString(
      string: button.title,
      attributes: [
        .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
        .foregroundColor: text
      ])
  }

  private func showCompanyProviderDialog(args: [String: Any]) -> [String: String]? {
    let title = args["title"] as? String ?? "Company provider"
    let subtitle = args["subtitle"] as? String ?? "Edit ChatGPT OpenAI endpoint"
    let providerLabel = args["providerLabel"] as? String ?? "OPENAI"
    let initialBaseUrl = args["baseUrl"] as? String ?? ""
    let initialToken = args["bearerToken"] as? String ?? ""

    NSApp.activate(ignoringOtherApps: true)

    let panel = DialogPanel(
      contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false)
    panel.title = title
    panel.isReleasedWhenClosed = false
    panel.level = .modalPanel
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.center()
    var accepted = false
    var resultBaseUrl = initialBaseUrl
    var resultToken = initialToken
    let messageHandler = DialogWebMessageHandler { body in
      let action = body["action"] as? String ?? "cancel"
      if action == "dragStart" {
        self.beginDialogDrag(panel)
        return
      }
      if action == "apply" {
        accepted = true
        resultBaseUrl = body["base_url"] as? String ?? ""
        resultToken = body["experimental_bearer_token"] as? String ?? ""
      } else {
        accepted = false
      }
      self.endDialogDrag()
      NSApp.stopModal()
    }

    let userContentController = WKUserContentController()
    userContentController.add(messageHandler, name: "dialog")
    let configuration = WKWebViewConfiguration()
    configuration.userContentController = userContentController

    let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 360), configuration: configuration)
    webView.setValue(false, forKey: "drawsBackground")
    panel.contentView = webView
    webView.loadHTMLString(companyProviderDialogHtml(
      title: title,
      subtitle: subtitle,
      providerLabel: providerLabel,
      baseUrl: initialBaseUrl,
      bearerToken: initialToken), baseURL: nil)

    panel.makeKeyAndOrderFront(nil)
    panel.orderFrontRegardless()
    panel.initialFirstResponder = webView
    panel.makeFirstResponder(webView)
    NSApp.runModal(for: panel)
    panel.orderOut(nil)

    guard accepted else {
      return nil
    }
    return [
      "base_url": resultBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines),
      "experimental_bearer_token": resultToken.trimmingCharacters(in: .whitespacesAndNewlines)
    ]
  }

  private func beginDialogDrag(_ panel: NSPanel) {
    endDialogDrag()
    let startMouse = NSEvent.mouseLocation
    let startOrigin = panel.frame.origin
    dialogDragMonitor = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDragged, .leftMouseUp]
    ) { [weak self, weak panel] event in
      guard let self = self, let panel = panel else {
        return event
      }
      if event.type == .leftMouseUp {
        self.endDialogDrag()
        return event
      }
      let currentMouse = NSEvent.mouseLocation
      panel.setFrameOrigin(NSPoint(
        x: startOrigin.x + currentMouse.x - startMouse.x,
        y: startOrigin.y + currentMouse.y - startMouse.y))
      return event
    }
  }

  private func endDialogDrag() {
    if let monitor = dialogDragMonitor {
      NSEvent.removeMonitor(monitor)
      dialogDragMonitor = nil
    }
  }

  private func companyProviderDialogHtml(
    title: String,
    subtitle: String,
    providerLabel: String,
    baseUrl: String,
    bearerToken: String
  ) -> String {
    return """
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
  :root {
    --surface: #FFFFFF;
    --panel: #FFFFFF;
    --ink: #202124;
    --muted: #687078;
    --deep: #6B52B5;
    --deep-2: #7C64C7;
    --rule: #D9DCE3;
    --accent: #6B52B5;
    --field-x: 28px;
    --field-w: 464px;
  }
  * { box-sizing: border-box; }
  html, body {
    width: 520px;
    height: 360px;
    margin: 0;
    overflow: hidden;
    background: transparent;
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", sans-serif;
    color: var(--ink);
  }
  body {
    border-radius: 0;
    border: 1px solid #D7D9E0;
    background: var(--surface);
    box-shadow: 0 18px 42px rgba(27, 31, 42, .18);
  }
  header {
    position: relative;
    height: 92px;
    display: grid;
    grid-template-columns: 112px 1fr;
    align-items: center;
    padding: 0 var(--field-x);
    background: var(--surface);
    border-bottom: 0;
  }
  .chip {
    width: 98px;
    height: 34px;
    border: 0;
    border-radius: 0;
    background: #F0ECFA;
    color: var(--accent);
    display: flex;
    align-items: center;
    justify-content: center;
    font-size: 12px;
    font-weight: 800;
    letter-spacing: 1.5px;
  }
  .headline {
    min-width: 0;
    border-left: 0;
  }
  .headline-inner {
    padding-left: 10px;
  }
  h1 {
    margin: 0;
    color: var(--ink);
    font-size: 21px;
    line-height: 22px;
    font-weight: 800;
    letter-spacing: 0;
  }
  .subtitle {
    margin-top: 6px;
    color: var(--muted);
    font-size: 12px;
    line-height: 14px;
    font-weight: 500;
    white-space: nowrap;
  }
  main {
    height: 267px;
    display: flex;
    flex-direction: column;
    padding: 6px var(--field-x) 30px;
    background: var(--surface);
  }
  .field {
    margin-bottom: 16px;
  }
  label {
    display: block;
    margin: 0 0 8px;
    width: var(--field-w);
    font-size: 13px;
    line-height: 12px;
    font-weight: 600;
    color: var(--ink);
  }
  input {
    display: block;
    width: var(--field-w);
    height: 42px;
    padding: 0 13px 0 40px;
    border: 1px solid var(--rule);
    border-radius: 0;
    outline: none;
    background: var(--panel);
    color: var(--ink);
    font-size: 13px;
    line-height: normal;
    font-weight: 560;
    font-family: inherit;
    box-shadow: 0 1px 2px rgba(27, 31, 42, .04);
    -webkit-appearance: none;
    transition: border-color .14s ease, box-shadow .14s ease;
  }
  input:hover {
    border-color: rgba(107, 82, 181, .62);
  }
  input:focus {
    border-color: var(--accent);
    box-shadow: 0 0 0 3px rgba(107, 82, 181, .14);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
    align-items: center;
    gap: 12px;
    width: var(--field-w);
    margin-top: auto;
    padding-top: 0;
  }
  button {
    min-width: 92px;
    height: 42px;
    border-radius: 0;
    font-size: 13px;
    font-weight: 760;
    font-family: inherit;
    cursor: pointer;
    -webkit-appearance: none;
    transition: transform .12s ease, box-shadow .12s ease, background-color .12s ease, border-color .12s ease;
  }
  button:hover {
    transform: translateY(-1px);
  }
  button:active {
    transform: translateY(1px) scale(.97);
  }
  button:focus-visible {
    outline: 3px solid rgba(107, 82, 181, .2);
    outline-offset: 2px;
  }
  #cancel {
    border: 1px solid var(--rule);
    background: var(--panel);
    color: var(--ink);
  }
  #cancel:hover {
    border-color: rgba(107, 82, 181, .52);
    background: #F8F7FC;
    box-shadow: 0 5px 12px rgba(27, 31, 42, .08);
  }
  #cancel:active {
    background: #F0ECFA;
    box-shadow: 0 2px 5px rgba(27, 31, 42, .06);
  }
  #apply {
    border: 1px solid var(--deep);
    background: var(--deep);
    color: #FFFDF8;
    box-shadow: 0 8px 18px rgba(107, 82, 181, .22);
  }
  #apply:hover {
    background: var(--deep-2);
    border-color: var(--deep-2);
    box-shadow: 0 10px 22px rgba(107, 82, 181, .3);
  }
  #apply:active {
    background: var(--deep);
    border-color: var(--deep);
    box-shadow: 0 3px 8px rgba(107, 82, 181, .18);
  }
  #closeDialog {
    position: absolute;
    top: 18px;
    right: 18px;
    min-width: 32px;
    width: 32px;
    height: 32px;
    padding: 0;
    border: 0;
    border-radius: 0;
    background: transparent;
    color: var(--muted);
  }
  #closeDialog:hover {
    background: #F1F2F5;
    color: var(--ink);
  }
  #closeDialog svg {
    width: 17px;
    height: 17px;
    fill: none;
    stroke: currentColor;
    stroke-width: 1.8;
    stroke-linecap: round;
  }
  .input-wrap {
    position: relative;
    width: var(--field-w);
  }
  .input-wrap > svg {
    position: absolute;
    z-index: 1;
    left: 13px;
    top: 12px;
    width: 18px;
    height: 18px;
    fill: none;
    stroke: #8B9099;
    stroke-width: 1.8;
    stroke-linecap: round;
    stroke-linejoin: round;
    pointer-events: none;
  }
  .token-wrap {
    position: relative;
    width: var(--field-w);
  }
  .token-wrap input {
    padding-right: 62px;
  }
  #toggleToken {
    position: absolute;
    top: 7px;
    right: 7px;
    min-width: 48px;
    height: 28px;
    border: 0;
    border-radius: 0;
    background: transparent;
    color: var(--deep);
    font-size: 11px;
    font-weight: 700;
  }
  #toggleToken:hover {
    background: rgba(31, 58, 55, .08);
  }
</style>
</head>
<body>
  <header>
    <div class="chip" id="provider"></div>
    <div class="headline">
      <div class="headline-inner">
        <h1 id="title"></h1>
        <div class="subtitle" id="subtitle"></div>
      </div>
    </div>
    <button id="closeDialog" type="button" aria-label="Close">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>
    </button>
  </header>
  <main>
    <div class="field">
      <label for="baseUrl">Base URL</label>
      <div class="input-wrap">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 13a5 5 0 0 0 7.1.1l2-2a5 5 0 0 0-7.1-7.1l-1.1 1.1"/><path d="M14 11a5 5 0 0 0-7.1-.1l-2 2A5 5 0 0 0 12 20l1.1-1.1"/></svg>
        <input id="baseUrl" autocomplete="off" spellcheck="false">
      </div>
    </div>
    <div class="field">
      <label for="token">Bearer Token</label>
      <div class="input-wrap token-wrap">
        <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="8" cy="15" r="3"/><path d="M10.2 12.8L19 4l2 2-2 2 1.5 1.5-2 2L17 10l-4.8 4.8"/></svg>
        <input id="token" type="text" autocomplete="off" spellcheck="false">
        <button id="toggleToken" type="button">隐藏</button>
      </div>
    </div>
    <div class="actions">
      <button id="cancel">Cancel</button>
      <button id="apply">Apply</button>
    </div>
  </main>
<script>
  const data = {
    title: \(jsonLiteral(title)),
    subtitle: \(jsonLiteral(subtitle)),
    providerLabel: \(jsonLiteral(providerLabel)),
    baseUrl: \(jsonLiteral(baseUrl)),
    bearerToken: \(jsonLiteral(bearerToken))
  };
  document.getElementById('provider').textContent = data.providerLabel;
  document.getElementById('title').textContent = data.title;
  document.getElementById('subtitle').textContent = data.subtitle;
  document.getElementById('baseUrl').value = data.baseUrl;
  document.getElementById('token').value = data.bearerToken;
  document.getElementById('closeDialog').addEventListener('click', () => {
    window.webkit.messageHandlers.dialog.postMessage({ action: 'cancel' });
  });
  document.querySelector('header').addEventListener('mousedown', event => {
    if (event.target.closest('#closeDialog')) {
      return;
    }
    window.webkit.messageHandlers.dialog.postMessage({ action: 'dragStart' });
  });
  document.getElementById('toggleToken').addEventListener('click', () => {
    const token = document.getElementById('token');
    const toggle = document.getElementById('toggleToken');
    const visible = token.type === 'text';
    token.type = visible ? 'password' : 'text';
    toggle.textContent = visible ? '显示' : '隐藏';
  });
  document.getElementById('cancel').addEventListener('click', () => {
    window.webkit.messageHandlers.dialog.postMessage({ action: 'cancel' });
  });
  document.getElementById('apply').addEventListener('click', () => {
    window.webkit.messageHandlers.dialog.postMessage({
      action: 'apply',
      base_url: document.getElementById('baseUrl').value,
      experimental_bearer_token: document.getElementById('token').value
    });
  });
  window.addEventListener('keydown', event => {
    if (event.key === 'Escape') {
      window.webkit.messageHandlers.dialog.postMessage({ action: 'cancel' });
    }
    if (event.key === 'Enter') {
      document.getElementById('apply').click();
    }
  });
  requestAnimationFrame(() => document.getElementById('baseUrl').focus());
</script>
</body>
</html>
"""
  }

  private func jsonLiteral(_ value: String) -> String {
    guard let data = try? JSONSerialization.data(withJSONObject: [value]),
          let json = String(data: data, encoding: .utf8),
          json.count >= 2 else {
      return "\"\""
    }
    return String(json.dropFirst().dropLast())
  }
}

private class DialogPanel: NSPanel {
  override var canBecomeKey: Bool {
    return true
  }

  override var canBecomeMain: Bool {
    return true
  }
}

private class DialogActionTarget: NSObject {
  private let action: () -> Void

  init(_ action: @escaping () -> Void) {
    self.action = action
  }

  @objc func invoke() {
    action()
  }
}

private class DialogWebMessageHandler: NSObject, WKScriptMessageHandler {
  private let onMessage: ([String: Any]) -> Void

  init(_ onMessage: @escaping ([String: Any]) -> Void) {
    self.onMessage = onMessage
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    onMessage(message.body as? [String: Any] ?? [:])
  }
}

private class PetOverlayDepthMessageHandler: NSObject, WKScriptMessageHandler {
  private let onDepthChange: (String) -> Void

  init(_ onDepthChange: @escaping (String) -> Void) {
    self.onDepthChange = onDepthChange
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    guard let depth = message.body as? String,
          depth == "foreground" || depth == "hidden" else {
      return
    }
    onDepthChange(depth)
  }
}

private class ZeroInsetTextFieldCell: NSTextFieldCell {
  override func drawingRect(forBounds rect: NSRect) -> NSRect {
    return rect
  }

  override func titleRect(forBounds rect: NSRect) -> NSRect {
    return rect
  }

  override func edit(
    withFrame rect: NSRect,
    in controlView: NSView,
    editor textObj: NSText,
    delegate: Any?,
    event: NSEvent?
  ) {
    super.edit(
      withFrame: rect,
      in: controlView,
      editor: textObj,
      delegate: delegate,
      event: event)
  }

  override func select(
    withFrame rect: NSRect,
    in controlView: NSView,
    editor textObj: NSText,
    delegate: Any?,
    start selStart: Int,
    length selLength: Int
  ) {
    super.select(
      withFrame: rect,
      in: controlView,
      editor: textObj,
      delegate: delegate,
      start: selStart,
      length: selLength)
  }
}

private class ZeroInsetSecureTextFieldCell: NSSecureTextFieldCell {
  override func drawingRect(forBounds rect: NSRect) -> NSRect {
    return rect
  }

  override func titleRect(forBounds rect: NSRect) -> NSRect {
    return rect
  }

  override func edit(
    withFrame rect: NSRect,
    in controlView: NSView,
    editor textObj: NSText,
    delegate: Any?,
    event: NSEvent?
  ) {
    super.edit(
      withFrame: rect,
      in: controlView,
      editor: textObj,
      delegate: delegate,
      event: event)
  }

  override func select(
    withFrame rect: NSRect,
    in controlView: NSView,
    editor textObj: NSText,
    delegate: Any?,
    start selStart: Int,
    length selLength: Int
  ) {
    super.select(
      withFrame: rect,
      in: controlView,
      editor: textObj,
      delegate: delegate,
      start: selStart,
      length: selLength)
  }
}
