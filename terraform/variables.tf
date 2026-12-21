variable "cloud_id" {
  description = "ID РѕР±Р»Р°РєР° Yandex Cloud"
  type        = string
}

variable "folder_id" {
  description = "ID РєР°С‚Р°Р»РѕРіР°"
  type        = string
}

variable "network_name" {
  description = "РРјСЏ VPC СЃРµС‚Рё"
  type        = string
  default     = "diplom-vpc"
}

variable "ssh_public_key_path" {
  description = "РџСѓС‚СЊ Рє РїСѓР±Р»РёС‡РЅРѕРјСѓ SSH-РєР»СЋС‡Сѓ"
  type        = string
}

variable "ssh_ansible_public_key_path" {
  description = "РџСѓС‚СЊ Рє РїСѓР±Р»РёС‡РЅРѕРјСѓ РєР»СЋС‡Сѓ РґР»СЏ Ansible"
  type        = string
}
variable "ubuntu_image_id" {
  description = "Fixed ID of Ubuntu 22.04 LTS image (do not auto-update)"
  type        = string
  default     = "fd82uu29gi6lqjrrial8"
}
