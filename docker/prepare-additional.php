<?php

// Build time (docker/Dockerfile), for a site with its own
// config/system/additional.php (instead of the shared one): the image runs
// it, then the cluster glue, like the shared one's ending:
//  1. kubernetes.php, last, so the cluster's environment variables win
//  2. StderrLogging::configure(), which rewrites the LOG configuration
// The site's file becomes additional.site.php and additional.php a wrapper
// around it. The glue is in the wrapper, not appended to the site's file: a
// `return` in there must not skip it (TYPO3 would run with the placeholder
// encryption key of docker/settings.php). A site's file that requires
// kubernetes.php itself decides where it comes; the wrapper then adds nothing.
// Only the image changes; the site's own file (DDEV) stays as it is.

$file = $argv[1] ?? '';
if (!is_file($file)) {
    fwrite(STDERR, "Usage: php prepare-additional.php <config/system/additional.php>\n");
    exit(1);
}
$siteFile = dirname($file) . '/additional.site.php';
if (!rename($file, $siteFile)) {
    fwrite(STDERR, "Cannot move {$file} to {$siteFile}\n");
    exit(1);
}

$wrapper = <<<'PHP'
<?php

// typo3-kate (written at build time, docker/prepare-additional.php): the
// site's own settings, then the cluster glue, unless the site's file has
// loaded it already
require __DIR__ . '/additional.site.php';
if (!in_array(realpath(__DIR__ . '/kubernetes.php'), get_included_files(), true)) {
    require __DIR__ . '/kubernetes.php';
    \B13\StderrLogging\StderrLogging::configure();
}

PHP;

file_put_contents($file, $wrapper);
echo "additional.php of the site: now additional.site.php, followed by kubernetes.php\n";
