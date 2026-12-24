<?php
/** Checks inside WordPress that Imagick makes the images, and that HTTPS works. */

$file = wp_upload_dir()['path'] . '/check.jpg';
imagejpeg(imagecreatetruecolor(600, 400), $file);
$editor = wp_get_image_editor($file);
if (!$editor instanceof WP_Image_Editor_Imagick) {
    WP_CLI::error('WordPress does not use Imagick but ' . get_debug_type($editor));
}
$editor->resize(300, 200);
foreach (['image/webp', 'image/avif'] as $type) {
    $saved = $editor->save(null, $type);
    if (is_wp_error($saved) || (new Imagick($saved['path']))->getImageWidth() !== 300) {
        WP_CLI::error("Imagick does not write $type");
    }
}
$answer = wp_remote_get('https://api.wordpress.org/core/version-check/1.7/');
if (is_wp_error($answer)) {
    WP_CLI::error('HTTPS does not work: ' . $answer->get_error_message());
}
WP_CLI::log('Imagick and HTTPS work');
