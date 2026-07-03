package governance.data_residency

import data.governance.lib

approved_regions := {"eu-west-1"}

# Policy 7: all resources must be deployed in an approved region.
#
# Scope note: region is a provider-level attribute (set once in the AWS
# provider block) and is absent from most individual resources' plan JSON,
# so it can't be checked directly per-resource. Instead this rule inspects
# aws_subnet.availability_zone (stripping the trailing AZ letter, e.g.
# "eu-west-1a" -> "eu-west-1") as a proxy for the provider's configured
# region. This covers resources placed in a subnet; it does not verify the
# region of provider-level or global resources that carry no AZ/subnet
# reference of their own.
deny[msg] {
	rc := input.resource_changes[_]
	rc.change.actions[_] == "create"
	rc.type == "aws_subnet"
	region := substring(rc.change.after.availability_zone, 0, count(rc.change.after.availability_zone) - 1)
	not approved_regions[region]
	msg := sprintf("governance/data-residency.md #7: %s is in region '%s', which is not an approved region", [rc.address, region])
}

# Policy 8: data-storage resources must have encryption at rest and
# versioning enabled.
deny[msg] {
	bucket := lib.created_resources("aws_s3_bucket")[_]
	name := lib.local_name(bucket.address)
	not has_encryption(name)
	msg := sprintf("governance/data-residency.md #8: S3 bucket '%s' has no server-side encryption configuration", [bucket.address])
}

deny[msg] {
	bucket := lib.created_resources("aws_s3_bucket")[_]
	name := lib.local_name(bucket.address)
	not has_versioning(name)
	msg := sprintf("governance/data-residency.md #8: S3 bucket '%s' does not have versioning enabled", [bucket.address])
}

has_encryption(name) {
	enc := lib.created_resources("aws_s3_bucket_server_side_encryption_configuration")[_]
	lib.local_name(enc.address) == name
}

has_versioning(name) {
	v := lib.created_resources("aws_s3_bucket_versioning")[_]
	lib.local_name(v.address) == name
	v.change.after.versioning_configuration[_].status == "Enabled"
}
