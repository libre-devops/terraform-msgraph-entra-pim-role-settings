variable "eligible_member_object_id" {
  description = "Object id of a user, or of a group of users, who may become a member of the admins. Null leaves nobody eligible, so the example applies anywhere."
  type        = string
  default     = null
}
