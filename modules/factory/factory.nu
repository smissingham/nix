
# Open an interactive Factory shell. Use "factory console" for recovery.
def main [] {
    main connect
}

# Connect over the private SSH socket using the guest password.
def "main connect" [] {
    let args = [
        -F /dev/null -t -e none
        -o "ProxyCommand=/run/current-system/sw/bin/socat STDIO UNIX-CONNECT:/run/factory-ssh.sock"
        -o IdentityAgent=none
        -o PreferredAuthentications=password
        -o ClearAllForwardings=yes
        -o StrictHostKeyChecking=accept-new
        -o "UserKnownHostsFile=~/.ssh/known_hosts.factory"
        -o SendEnv=COLORTERM
    ]
    exec ssh ...$args factory
}

# Open the private serial console for first boot or recovery.
def "main console" [] {
    print --stderr "Factory console: press Enter to wake it, Ctrl+] to disconnect."
    exec /run/wrappers/bin/sudo /run/current-system/sw/bin/socat -,rawer,escape=0x1d UNIX-CONNECT:/run/factory/console.sock
}

# Show the VM service state.
def "main status" [] {
    exec systemctl status factory-v2.service
}

# Follow the host's VM logs.
def "main logs" [] {
    exec journalctl -u factory-v2.service -u factory-v2-provision.service -u factory-workspace.service -n 50 -f
}

# Start the VM.
def "main start" [] {
    exec /run/wrappers/bin/sudo /run/current-system/sw/bin/systemctl start factory-v2.service
}

# Request a graceful shutdown.
def "main stop" [] {
    exec /run/wrappers/bin/sudo /run/current-system/sw/bin/systemctl stop factory-v2.service
}

# Shut down and start the VM.
def "main restart" [] {
    exec /run/wrappers/bin/sudo /run/current-system/sw/bin/systemctl restart factory-v2.service
}

# Erase the guest disk and boot a fresh Factory from the installed seed.
def "main reset" [] {
    print --stderr "This deletes the VM disk, including guest credentials and app data."
    print --stderr "Only the shared workspace survives. Back up guest-only work first."
    if (input "Type RESET to continue: ") != "RESET" {
        print "Cancelled."
        return
    }
    ^/run/wrappers/bin/sudo /run/current-system/sw/bin/systemctl start factory-v2-reset.service
    rm --force ~/.ssh/known_hosts.factory
    print "Use factory console to set the guest password."
    main start
}
