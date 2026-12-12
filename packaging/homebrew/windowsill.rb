# Homebrew cask for Windowsill. Lives in cosmedex/homebrew-tap as Casks/windowsill.rb.
# Update version and sha256 for each release (shasum -a 256 Windowsill-<version>.dmg).
cask "windowsill" do
  version "1.0.0"
  sha256 "REPLACE_WITH_SHA256_OF_THE_DMG"

  url "https://github.com/cosmedex/Windowsill-for-Mac/releases/download/v#{version}/Windowsill-#{version}.dmg"
  name "Windowsill"
  desc "Live local weather as calm ambient animation on the desktop"
  homepage "https://github.com/cosmedex/Windowsill-for-Mac"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :sonoma"

  app "Windowsill.app"

  uninstall quit: "io.github.cosmedex.windowsill"

  zap trash: [
    "~/Library/Containers/io.github.cosmedex.windowsill",
    "~/Library/Application Scripts/io.github.cosmedex.windowsill",
  ]
end
