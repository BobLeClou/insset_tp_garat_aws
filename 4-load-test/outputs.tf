output "vegeta_public_ip" {
  description = "IP publique de l'injecteur (ssh -i labsuser.pem ubuntu@<ip>)."
  value       = aws_instance.vegeta.public_ip
}
