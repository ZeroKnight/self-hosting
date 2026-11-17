#!/bin/sh

DATABASE_PASSWORD="$(cat /run/secrets/miniflux-db-password)"
conn_file=/tmp/miniflux-db-connstring

echo "user=$DATABASE_USER password=$DATABASE_PASSWORD dbname=$DATABASE_NAME sslmode=disable" >$conn_file
export DATABASE_URL_FILE=$conn_file

exec /usr/bin/miniflux "$@"
