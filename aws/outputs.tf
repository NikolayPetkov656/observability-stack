output "open_terminal" {
  value = "aws ssm start-session --region ${var.region} --target ${aws_instance.server.id}"
}

output "open_grafana" {
  description = "Then visit http://localhost:3000"
  value       = "aws ssm start-session --region ${var.region} --target ${aws_instance.server.id} --document-name AWS-StartPortForwardingSession --parameters portNumber=3000,localPortNumber=3000"
}
