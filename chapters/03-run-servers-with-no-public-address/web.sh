#!/bin/bash
# Startup script of the private web servers: the page says which machine answered.
apt-get update -q && apt-get install -y -q nginx
echo "served by $(hostname)" > /var/www/html/index.html
