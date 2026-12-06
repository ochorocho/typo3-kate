<?php

/**
 * Before the trusted hosts check: probes use the pod IP as Host header, which
 * no site's trustedHostsPattern allows. That check is the first middleware of
 * the "core" stack, which runs before the frontend stack, so the health check
 * is registered there. The "frontend" entry is for TYPO3 versions that still
 * check the host in the frontend stack; health checks must not depend on site
 * resolution or page rendering either.
 */
$healthCheck = [
    'target' => \Bmack\K8sHealth\Middleware\HealthCheck::class,
    'before' => [
        'typo3/cms-core/verify-host-header',
        'typo3/cms-core/normalized-params-attribute',
    ],
];

return [
    'core' => [
        'bmack/k8s-health' => $healthCheck,
    ],
    'frontend' => [
        'bmack/k8s-health' => $healthCheck,
    ],
];
