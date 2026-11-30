<?php

// Build time (docker/Dockerfile), for a site with its own
// config/system/additional.php (instead of the shared one): make it end like
// the shared one, with the cluster glue. Last, so the cluster's environment
// variables win over the site's settings:
//  1. kubernetes.php
//  2. StderrLogging::configure(), which rewrites the LOG configuration
// A file that already requires kubernetes.php is left as it is. Only the
// image's copy changes; the site's own file (DDEV) stays without it.

$file = $argv[1] ?? '';
if (!is_file($file)) {
    fwrite(STDERR, "Usage: php prepare-additional.php <config/system/additional.php>\n");
    exit(1);
}
$code = file_get_contents($file);

// The code without comments, so a comment that mentions it doesn't count
$codeOnly = '';
foreach (token_get_all($code) as $token) {
    if (is_array($token) && in_array($token[0], [T_COMMENT, T_DOC_COMMENT], true)) {
        continue;
    }
    $codeOnly .= is_array($token) ? $token[1] : $token;
}
if (preg_match('~\b(require|include)(_once)?\b[^;]*kubernetes\.php~', $codeOnly)) {
    echo "additional.php of the site already requires kubernetes.php: unchanged\n";
    exit(0);
}

// A closing tag at the end would print the appended code instead of running it
$code = preg_replace('~\?>\s*$~', '', rtrim($code));

$code .= <<<'PHP'


// typo3-kate (added at build time, docker/prepare-additional.php): the
// cluster glue last, so it wins
require __DIR__ . '/kubernetes.php';
\B13\StderrLogging\StderrLogging::configure();

PHP;

file_put_contents($file, $code);
echo "additional.php of the site: kubernetes.php added at the end\n";
