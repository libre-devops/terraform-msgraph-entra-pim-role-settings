variable "approver_group_object_id" {
  description = "Object id of a group whose members approve activating Message Center Reader. Null leaves approval off, so the example applies anywhere."
  type        = string
  default     = null
}

variable "notification_email" {
  description = "An extra address for the activation alert. Null sends it to the default recipients only."
  type        = string
  default     = null
}
