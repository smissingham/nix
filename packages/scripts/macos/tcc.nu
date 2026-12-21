#!/usr/bin/env nu

const common_services = [
  "Accessibility"
  "AddressBook"
  "All"
  "AppleEvents"
  "BluetoothAlways"
  "Calendar"
  "Camera"
  "ContactsFull"
  "ContactsLimited"
  "DeveloperTool"
  "Facebook"
  "FileProviderPresence"
  "ListenEvent"
  "Liverpool"
  "MediaLibrary"
  "Microphone"
  "Motion"
  "Photos"
  "PhotosAdd"
  "PostEvent"
  "Reminders"
  "ScreenCapture"
  "ShareKit"
  "SinaWeibo"
  "Siri"
  "SpeechRecognition"
  "SystemPolicyAllFiles"
  "SystemPolicyDesktopFolder"
  "SystemPolicyDeveloperFiles"
  "SystemPolicyDocumentsFolder"
  "SystemPolicyDownloadsFolder"
  "SystemPolicyNetworkVolumes"
  "SystemPolicyRemovableVolumes"
  "TencentWeibo"
  "Twitter"
  "Ubiquity"
  "Willow"
]

def user-db [] {
  # macOS 27 moved the user database into a protected, UUID-named container.
  let files = (^/usr/sbin/lsof -a -u (^/usr/bin/id -u) -c tccd -Fn | complete)
  $files.stdout
    | parse -r '(?m)^n(?P<path>/.*/com\.apple\.TCC/TCC\.db)$'
    | get -o 0.path
    | default $"($env.HOME)/Library/Application Support/com.apple.TCC/TCC.db"
}

def "main services" [] {
  $common_services | sort
}

def "main list" [] {
  let query = "select replace(service, 'kTCCService', '') as service, client, client_type,
    auth_value, auth_reason, datetime(last_modified, 'unixepoch', 'localtime') as last_modified
    from access order by service, client;"
  let databases = {system: "/Library/Application Support/com.apple.TCC/TCC.db", user: (user-db)}
  mut readable = 0
  for db in ($databases | transpose scope path) {
    let result = (^/usr/bin/sqlite3 -readonly -header -column $db.path $query | complete)
    if $result.exit_code != 0 {
      print -e $"Skipping ($db.scope) permissions: ($result.stderr | str trim)"
      continue
    }
    print $"($db.scope) permissions"
    print $result.stdout
    $readable += 1
  }
  if $readable == 0 { exit 1 }
}

# Reset permissions. An unscoped "All" immediately reboots the Mac.
def "main reset" [
  service: string
  client?: string
] {
  let name = ($service | str replace -r '^kTCCService' '')
  if $client == null and ($name | str downcase) == "all" {
    # Authorize before Accessibility disappears; reset as the invoking user.
    ^/usr/bin/sudo /bin/sh -c '
      trap "" HUP
      /usr/bin/sudo -H -u "#$SUDO_UID" -- /usr/bin/tccutil reset All &&
        exec /sbin/shutdown -r now
    '
    return
  }
  ^/usr/bin/tccutil reset $name ...([$client] | compact)
}

def main [] {
  print "usage: tcc [services|list|reset <service> [bundle-id]]"
  print "examples:"
  print "  tcc list"
  print "  tcc reset All  — immediately reboots after reset"
  print "  tcc reset ScreenCapture com.apple.Terminal"
}
