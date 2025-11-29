#!/bin/bash
# Script to encrypt Ansible Vault file

echo "Encrypting Ansible Vault file..."
ansible-vault encrypt group_vars/backend_servers/vault.yml

echo "Done! To edit the file later, use:"
echo "  ansible-vault edit group_vars/backend_servers/vault.yml"

