#!/usr/bin/env bash
# Checks that a server is really protected. It creates a test account, so use it
# only on a throwaway machine. Run as root.

set -euo pipefail

fail() {
  echo "FAILED: $1"
  exit 1
}

echo "Services are running"
systemctl is-active ssh ufw auditd unattended-upgrades

echo "SSH refuses passwords and root"
ssh_settings=$(sshd -T)
grep -q '^passwordauthentication no' <<< "$ssh_settings" || fail "SSH accepts passwords"
grep -q '^permitrootlogin no' <<< "$ssh_settings" || fail "SSH accepts root"

echo "The firewall blocks incoming traffic"
ufw status verbose | grep 'deny (incoming)' || fail "incoming traffic is allowed"

echo "Every audit rule is loaded"
rules_in_file=$(grep -cE '^-(a|w)' /etc/audit/rules.d/50-cis.rules)
rules_loaded=$(auditctl -l | grep -cE '^-(a|w)')
echo "$rules_loaded of $rules_in_file"
[ "$rules_loaded" -eq "$rules_in_file" ] || fail "some audit rules are missing"

echo "Early startup events are recorded after a restart"
grep -q 'audit=1' /boot/grub/grub.cfg || fail "the boot setting is missing"

echo "An account locks after 5 wrong passwords"
apt-get install -y pamtester > /dev/null
good_password='Correct-Horse-7-Battery'
useradd --create-home test-user
echo "test-user:$good_password" | chpasswd

log_in() {
  echo "$1" | pamtester login test-user authenticate acct_mgmt > /dev/null 2>&1
}

log_in "$good_password" || fail "the correct password was refused"
for _ in 1 2 3 4 5; do
  if log_in "wrong-password"; then fail "a wrong password was accepted"; fi
done
if log_in "$good_password"; then fail "the account did not lock"; fi

faillock --user test-user --reset
log_in "$good_password" || fail "the account did not unlock"

echo "Weak passwords are refused"
if echo "test-user:abc" | chpasswd 2> /dev/null; then fail "a weak password was accepted"; fi

echo "All checks passed"
