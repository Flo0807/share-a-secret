#!/bin/sh
# Run on a manager. Keep the web service stopped until grants are verified.
set -eu
app=share-a-secret_app
migration=share-a-secret_migrate

docker service scale --detach=false "$app=0" "$migration=0"
old=$(docker service ps --no-trunc -q "$migration")
docker service scale --detach=true "$migration=1"

# A completed task from an earlier deployment must never satisfy this check.
deadline=$(($(date +%s) + 900))
while [ "$(date +%s)" -lt "$deadline" ]; do
  tasks=$(docker service ps --no-trunc -q "$migration")
  for id in $tasks; do
    if printf '%s\n' "$old" | grep -Fxq "$id"; then continue; fi
    state=$(docker inspect --type task --format '{{.Status.State}}' "$id")
    case "$state" in
      complete)
        code=$(docker inspect --type task --format '{{.Status.ContainerStatus.ExitCode}}' "$id")
        [ "$code" = 0 ] || exit 1
        docker service scale --detach=true "$migration=0"
        echo 'Migration complete. Check the database grants before starting the app.'
        exit 0 ;;
      failed|rejected|shutdown|orphaned|remove)
        echo "Migration task $id ended in state $state. Inspect the service logs." >&2
        exit 1 ;;
    esac
  done
  sleep 2
done
echo 'Migration timed out. Check the task before retrying. The app remains stopped.' >&2
exit 1
