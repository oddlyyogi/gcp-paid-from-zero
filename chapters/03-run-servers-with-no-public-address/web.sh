#!/bin/bash
# Startup script: install a web server; the page names the machine.
apt-get update -q && apt-get install -y -q nginx
echo "served by $(hostname)" > /var/www/html/index.html
