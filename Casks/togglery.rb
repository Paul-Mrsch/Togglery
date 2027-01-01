cask "togglery" do
  version "0.1.2"
  sha256 "7b6549ef5173305a1f19a59662f48b5522f4cbc5148c9ae86da19a71608e10ac"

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
