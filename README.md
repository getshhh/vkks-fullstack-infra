# VKKS инфра

1. Скопируй `terraform.tfvars.example` в `terraform.tfvars` и заполни логины VKCS и секреты MySQL.
2. Запусти `terraform init && terraform apply`.
3. В каталоге `ansible/` выполни `ansible-playbook playbook.yml` (секреты походу шифруй через Ansible Vault).
4. Для полного цикла с проверками юзай `./run-all.sh`.

