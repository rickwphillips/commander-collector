<?php
/**
 * Tests for php-api/lib/anthropic.php
 *
 * The current models think by default, so a Messages API response can begin
 * with `thinking` blocks. These pin anthropicText() to reading by block type
 * instead of by position. Run with:
 *
 *   php tests/php/anthropic.test.php
 *
 * Exit code 0 = all pass, 1 = failures.
 */

require_once __DIR__ . '/../../app/php-api/lib/anthropic.php';

$cases = [
    'text-only response' => [
        ['content' => [['type' => 'text', 'text' => '["a","b"]']]],
        '["a","b"]',
    ],
    'thinking block before the text' => [
        ['content' => [
            ['type' => 'thinking', 'thinking' => '', 'signature' => 'sig'],
            ['type' => 'text', 'text' => '{"x":0.1}'],
        ]],
        '{"x":0.1}',
    ],
    'text split around a tool_use block' => [
        ['content' => [
            ['type' => 'text', 'text' => 'Checking. '],
            ['type' => 'tool_use', 'id' => 't1', 'name' => 'get_card', 'input' => ['name' => 'Sol Ring']],
            ['type' => 'text', 'text' => 'Done.'],
        ]],
        'Checking. Done.',
    ],
    'bare content array (tool loop passes $content)' => [
        [['type' => 'thinking', 'thinking' => ''], ['type' => 'text', 'text' => 'Answer']],
        'Answer',
    ],
    'thinking only (max_tokens spent before any text)' => [
        ['content' => [['type' => 'thinking', 'thinking' => '', 'signature' => 'sig']]],
        '',
    ],
    'empty content' => [['content' => []], ''],
    'null response (failed json_decode)' => [null, ''],
];

$failures = array_filter(array_map(
    function (string $label, array $case): ?string {
        [$input, $expected] = $case;
        $actual = anthropicText($input);
        $ok = $actual === $expected;
        echo ($ok ? '  ✓ ' : '  ✗ ') . $label . "\n";
        return $ok ? null : "$label: expected " . json_encode($expected) . ', got ' . json_encode($actual);
    },
    array_keys($cases),
    $cases
));

$modelChecks = [
    'ANTHROPIC_MODEL_RULES is undated' => !preg_match('/-\d{8}$/', ANTHROPIC_MODEL_RULES),
    'ANTHROPIC_MODEL_VISION is undated' => !preg_match('/-\d{8}$/', ANTHROPIC_MODEL_VISION),
];
foreach ($modelChecks as $label => $ok) {
    echo ($ok ? '  ✓ ' : '  ✗ ') . $label . "\n";
    if (!$ok) $failures[] = $label;
}

$total = count($cases) + count($modelChecks);
echo "\n" . str_repeat('─', 50) . "\n";
echo ($total - count($failures)) . ' passed, ' . count($failures) . " failed\n";

if ($failures) {
    echo "\nFailed tests:\n  - " . implode("\n  - ", $failures) . "\n";
    exit(1);
}
exit(0);
