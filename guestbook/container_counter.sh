#!/bin/bash

CONTAINER_COUNT=3

cd "$(dirname "$0")" || exit 1

while true; do
	CONDITION=$(docker ps | grep guestbook-web | wc -l)

	if [ "$CONDITION" -lt "$CONTAINER_COUNT" ]; then
		docker compose up -d --scale web=$CONTAINER_COUNT
	fi

	sleep 10
done
