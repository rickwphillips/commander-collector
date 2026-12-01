<?php
/**
 * Shared Anthropic Messages API settings for the PHP endpoints.
 *
 * Model IDs live here so a model retirement is a one-line change. Both models
 * think by default, so a response can begin with `thinking` blocks: always read
 * the reply through anthropicText(), never `content[0]['text']`, and size
 * `max_tokens` for thinking plus the answer.
 */

if (!defined('ANTHROPIC_MODEL_RULES')) {
    /** Rules guru chat, self-corrections, and suggested-question generation. */
    define('ANTHROPIC_MODEL_RULES', 'claude-haiku-5-5');
}

if (!defined('ANTHROPIC_MODEL_VISION')) {
    /** Card scanner: name OCR and find-card bounding boxes. */
    define('ANTHROPIC_MODEL_VISION', 'claude-sonnet-5-5');
}

if (!function_exists('anthropicText')) {
    /** Concatenated text of every `text` block in a Messages API response (or content array). */
    function anthropicText(?array $response): string {
        $blocks = $response['content'] ?? $response ?? [];
        $texts = array_map(
            fn($block) => is_array($block) && ($block['type'] ?? '') === 'text' ? ($block['text'] ?? '') : '',
            is_array($blocks) ? $blocks : []
        );
        return implode('', $texts);
    }
}
