<?php
/** A must-use plugin: answers requests of WordPress pages itself, so that a slow WordPress.org does not look like a PHP fault. */

if (!defined('WP_CLI')) {
    add_filter('pre_http_request', fn () => ['headers' => [], 'body' => '', 'cookies' => [], 'response' => ['code' => 503, 'message' => 'Not available']]);
}
