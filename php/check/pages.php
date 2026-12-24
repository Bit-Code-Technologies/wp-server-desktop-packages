<?php
/** Logs in to WordPress and opens admin pages. */

const SITE = 'http://web:8080';

$browser = curl_init();
curl_setopt_array($browser, [CURLOPT_RETURNTRANSFER => true, CURLOPT_COOKIEFILE => '', CURLOPT_FOLLOWLOCATION => true]);
$open = function (string $path, string $text, ?array $form = null) use ($browser): void {
    curl_setopt($browser, CURLOPT_URL, SITE . $path);
    $form === null
        ? curl_setopt($browser, CURLOPT_HTTPGET, true)
        : curl_setopt($browser, CURLOPT_POSTFIELDS, http_build_query($form));
    $page = curl_exec($browser);
    $status = curl_getinfo($browser, CURLINFO_RESPONSE_CODE);
    if ($status !== 200 || !str_contains((string) $page, $text)) {
        $words = preg_replace('/\s+/', ' ', strip_tags(preg_replace('~<(style|script).*?</\1>~s', '', (string) $page)));
        $address = curl_getinfo($browser, CURLINFO_EFFECTIVE_URL);
        fwrite(STDERR, "$path answers $status at $address without \"$text\": " . substr($words, 0, 300) . "\n");
        exit(1);
    }
};
for ($try = 0; $try < 100 && !(@fsockopen('web', 8080) && @fsockopen('127.0.0.1', 9000)); $try++) {
    usleep(100_000);
}
$open('/', '</html>');
$open('/wp-login.php', 'user_login');
$open('/wp-login.php', 'wp-admin-bar', ['log' => 'admin', 'pwd' => 'admin', 'testcookie' => 1]);
foreach (['index', 'plugins', 'upload', 'post-new', 'site-health', 'site-health.php?tab=debug'] as $page) {
    $open('/wp-admin/' . (str_contains($page, '?') ? $page : "$page.php"), 'wp-admin-bar');
}
echo "all pages open\n";
