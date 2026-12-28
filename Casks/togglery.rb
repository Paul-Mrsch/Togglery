cask "togglery" do
  version "0.1.1"
  sha256 "e8f7348b17285bf825dd00c3c4d767f4aedc32f9db6554f688de6ba8a2fc5d7a"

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
