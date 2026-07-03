# Added directly by a developer without going through governance-review —
# this file exists to demonstrate the CI gate, not as real infrastructure.
resource "aws_instance" "debug_box" {
  ami           = "ami-0c55b159cbfafe1f0"
  instance_type = "t3.micro"
}
