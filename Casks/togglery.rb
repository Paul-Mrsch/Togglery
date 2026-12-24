cask "togglery" do
  version "0.1.0"
  sha256 "37750c50f02e2d703ae9776774be8826a0d79a37b042d1ca62d7e2d00f95e56c"

  url "https://github.com/Paul-Mrsch/Togglery/releases/download/v#{version}/Togglery-#{version}.dmg"
  name "Togglery"
  desc "Menu bar switches for everyday settings"
  homepage "https://github.com/Paul-Mrsch/Togglery"

  auto_updates true
  depends_on macos: :tahoe

  app "Togglery.app"

  uninstall launchctl: "com.pmareschi.togglery.helper",
            quit:      "com.pmareschi.togglery"

  zap trash: [
    "~/Library/Caches/com.pmareschi.togglery",
    "~/Library/HTTPStorages/com.pmareschi.togglery",
    "~/Library/Preferences/com.pmareschi.togglery.plist",
  ]
end
