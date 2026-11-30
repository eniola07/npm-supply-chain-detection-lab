"use strict";

// Lab harness only. simulate.sh uses this to count what the listener has
// received. It is a separate, labelled script so the detection rules can tell
// it apart from the fake worm.
fetch(process.env.LAB_LISTENER_URL + "/requests")
  .then(async (response) => {
    if (!response.ok) process.exit(1);
    process.stdout.write(await response.text());
  })
  .catch(() => process.exit(1));
