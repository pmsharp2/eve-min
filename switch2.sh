#!/bin/bash

# Set up directory variables
dir=$(
  cd "$(dirname "${BASH_SOURCE[0]}")"
  pwd -P
)
clientlist="$dir/characters.json"
data="$dir/data"
clientdata="$data/clients.json"
cycledata="$data/cycle.txt"

# Initialize magic variables
flags="$1"                   # makes code more readable
windowclass="steam_app_8500" # use steam_app_default for lutris

# Refresh active client list ("r")
if [[ "$flags" == r* ]]; then

  # Clean up existing client files
  rm "$clientdata"

  # placeholder json
  result="{}"

  # Store client IDs of active characters
  # Iterate over accounts storing position
  while IFS= read -r account; do
    pos=$(jq -r '.position' <<<"$account")
    # Iterate over characters names
    while IFS= read -r char; do
      # Get kwin ID for character name
      client_id=$(kdotool search --name "$char")
      if [[ -n "$client_id" ]]; then
        # If the kwin ID is not null append the position and the client_id to results to be written later
        result=$(jq --arg cid "$client_id" --arg pos "$pos" '. + {($pos): $cid}' <<<"$result")
        # Break one a character is found
        break
      fi
    done < <(jq -r '.characters[]' <<<"$account")
  done < <(jq -c '.accounts[]' characters.json)

  echo "$result" >"$clientdata"

  # If this was just a refresh (e.g., "r", not "rf"), stop now
  if [ "$flags" == r ]; then
    exit

  # Trim "r" from two-digit flags (e.g., "r1" -> "1", etc.)
  else
    flags=$(echo "$1" | cut -c 2-)
  fi
fi

# Kill all clients ("k")
if [ "$flags" == k ]; then
  pkill "exefile.exe"
  exit

# Minimize all clients ("m")
elif [ "$flags" == m ]; then

  # Use kdotool to find EVE clients
  for client in $(jq -r '.[]' $clientdata); do
    kdotool windowminimize "$client"
  done
  exit
fi

# Ensure client file exists before continuing
if [ ! -f "$clientdata" ]; then
  echo "cliendata missing"
  exit

# Map client data to a temporary array
else
  # Load JSON keys and values into arrays
  mapfile -t keys < <(jq -r 'keys_unsorted[]' $clientdata | sort -n)
  mapfile -t clients < <(jq -r '.[]' $clientdata)
  clientcount="${#keys[@]}"
fi

# Forward/backward cycling ("f") ("b")
if [[ "$flags" == f || "$flags" == b ]]; then

  # Read current cycle from disk
  currentcycle=$(cat "$cycledata")
  echo $currentcycle

  # Increment cycle forward
  if [ "$flags" == f ]; then
    ((currentcycle++))

    # Wrap cycle to start
    if [ "$currentcycle" -ge "$clientcount" ]; then
      ((currentcycle = 0))
    fi

  # Decrement cycle backward
  elif [ "$flags" == b ]; then
    ((currentcycle--))

    # Wrap cycle to end
    if [ "$currentcycle" -lt 0 ]; then
      ((currentcycle = "$clientcount" - 1))
    fi
  fi

  # Save new cycle to disk
  echo "$currentcycle" >"$cycledata"

  # Set target to current cycle
  target="${clients["$currentcycle"]}"

# Specific index target selection ("1") ("2")..
else
  client_id=$(jq -r --arg pos "$flags" '.[$pos] // empty' $clientdata)
  if [[ -z "$client_id" ]]; then
    echo "Client $pos does not exist."
    exit 0
  fi
  # Set target to specified position
  target=$client_id
  echo $target
fi

# Create a temporary kwin script
script=$(mktemp)
sed "s/\$TARGET/$target/" $(dirname $0)/switch.js >$script
script_id=$(qdbus6 org.kde.KWin /Scripting loadScript $script)

# Run script via qdbus
qdbus6 org.kde.KWin /Scripting/Script$script_id run
qdbus6 org.kde.KWin /Scripting/Script$script_id stop
