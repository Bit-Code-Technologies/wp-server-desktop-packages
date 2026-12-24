<?php
/** Waits until the database answers. */

mysqli_report(MYSQLI_REPORT_OFF);
for ($try = 0; $try < 120; $try++) {
    if (@mysqli_connect('db', 'root', '', 'wp')) {
        exit(0);
    }
    usleep(500_000);
}
fwrite(STDERR, 'the database does not answer: ' . mysqli_connect_error() . "\n");
exit(1);
