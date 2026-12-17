import AppKit

final class AboutWindow: NSWindow {
  private let email = "alex.experiense@gmail.com"

  init() {
    super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 360),
               styleMask: [.titled, .closable, .fullSizeContentView],
               backing: .buffered, defer: false)
    title = NSLocalizedString("About Total Jingle Bells", comment: "")
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isReleasedWhenClosed = false
    collectionBehavior = .moveToActiveSpace
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 7
    stack.translatesAutoresizingMaskIntoConstraints = false
    let content = contentView!
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
    ])
    let icon = NSImageView(image: NSApp.applicationIconImage)
    icon.imageScaling = .scaleProportionallyUpOrDown
    icon.widthAnchor.constraint(equalToConstant: 112).isActive = true
    icon.heightAnchor.constraint(equalToConstant: 112).isActive = true
    stack.addArrangedSubview(icon)
    let name = NSTextField(labelWithString: "Total Jingle Bells")
    name.font = .systemFont(ofSize: 25, weight: .bold)
    stack.addArrangedSubview(name)
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    let label = NSTextField(labelWithString: String(format: NSLocalizedString("Version %@", comment: ""), version))
    label.textColor = .secondaryLabelColor
    stack.addArrangedSubview(label)
    stack.setCustomSpacing(20, after: label)
    let address = NSButton(title: email, target: self, action: #selector(writeEmail))
    address.isBordered = false
    address.contentTintColor = .linkColor
    address.toolTip = NSLocalizedString("Email the author", comment: "")
    let author = NSStackView(views: [NSTextField(labelWithString: NSLocalizedString("Author", comment: "")), address])
    author.orientation = .horizontal
    stack.addArrangedSubview(author)
    stack.setCustomSpacing(20, after: author)
    let coffee = NSButton(title: NSLocalizedString("Buy me a coffee", comment: ""), target: self, action: #selector(donate))
    coffee.bezelStyle = .rounded
    coffee.controlSize = .large
    coffee.image = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)
    coffee.imagePosition = .imageLeading
    coffee.bezelColor = .systemBlue
    coffee.toolTip = NSLocalizedString("Support the author on DonationAlerts", comment: "")
    stack.addArrangedSubview(coffee)
    center()
  }

  @objc private func writeEmail() {
    NSWorkspace.shared.open(URL(string: "mailto:" + email)!)
  }

  @objc private func donate() {
    NSWorkspace.shared.open(URL(string: "https://www.donationalerts.com/r/atticusrock")!)
  }
}
