-- Insert Test Cards for Search Testing
-- Use this script when catalog import is blocked by firewall
-- Run with: docker exec mtcg-postgres psql -U mtcg -d mtcg -f /path/to/this/file

-- Or directly: docker exec mtcg-postgres psql -U mtcg -d mtcg < scripts/insert_test_cards.sql

DO $$
DECLARE
    v_game_id UUID;
BEGIN
    -- Get Magic: The Gathering game_id
    SELECT id INTO v_game_id FROM game WHERE code = 'mtg' LIMIT 1;

    IF v_game_id IS NULL THEN
        RAISE EXCEPTION 'Magic: The Gathering game not found. Run infrastructure setup first.';
    END IF;

    -- Check if test cards already exist
    IF EXISTS (SELECT 1 FROM catalog_item WHERE canonical_name = 'Brothers Yamazaki') THEN
        RAISE NOTICE 'Test cards already exist. Skipping insert.';
        RETURN;
    END IF;

    -- Insert test cards with various types for comprehensive testing
    INSERT INTO catalog_item (
        id,
        game_id,
        canonical_name,
        set_code,
        collector_number,
        rarity,
        type_line,
        oracle_text,
        mana_cost,
        cmc,
        attributes,
        image_uri,
        released_at,
        is_reprint,
        is_digital
    ) VALUES
        -- Brotherhood cards (for "Brother" search)
        (
            gen_random_uuid(),
            v_game_id,
            'Brothers Yamazaki',
            'CHK',
            '160',
            'uncommon',
            'Legendary Creature — Human Samurai',
            'Bushido 1. If there are exactly two permanents named Brothers Yamazaki on the battlefield, the "legend rule" doesn''t apply to them.',
            '{2}{R}',
            3,
            '{"power": "2", "toughness": "1", "colors": ["R"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/a/c/acef8c94-469b-4a76-b507-25b51f2501ab.jpg',
            '2004-10-01',
            false,
            false
        ),
        (
            gen_random_uuid(),
            v_game_id,
            'Brotherhood of the Coast',
            'PLC',
            '80',
            'common',
            'Creature — Human Pirate',
            'As Brotherhood of the Coast enters the battlefield, choose a creature type. Brotherhood of the Coast is the chosen type in addition to its other types.',
            '{2}{U}{U}',
            4,
            '{"power": "3", "toughness": "3", "colors": ["U"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/c/d/cd85a32e-1154-4e42-9c1f-a88cda7bc67a.jpg',
            '2007-02-02',
            false,
            false
        ),
        (
            gen_random_uuid(),
            v_game_id,
            'Brotherhood Verge Ranger',
            'ONE',
            '219',
            'uncommon',
            'Creature — Phyrexian Elf Scout',
            'Toxic 1. Whenever Brotherhood Verge Ranger deals combat damage to a player, conjure a card named Forest into your hand.',
            '{1}{G}',
            2,
            '{"power": "2", "toughness": "2", "colors": ["G"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/b/v/bv12345.jpg',
            '2023-02-10',
            false,
            false
        ),

        -- Classic staples (for variety)
        (
            gen_random_uuid(),
            v_game_id,
            'Lightning Bolt',
            'LEA',
            '161',
            'common',
            'Instant',
            'Lightning Bolt deals 3 damage to any target.',
            '{R}',
            1,
            '{"colors": ["R"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/c/e/ce711943-c1a1-43a0-8b89-8d169cfb8e06.jpg',
            '1993-08-05',
            false,
            false
        ),
        (
            gen_random_uuid(),
            v_game_id,
            'Sol Ring',
            'LEA',
            '268',
            'uncommon',
            'Artifact',
            '{T}: Add {C}{C}.',
            '{1}',
            1,
            '{"colors": []}'::jsonb,
            'https://cards.scryfall.io/normal/front/4/c/4cd8b638-a672-4774-9df1-fc16970ec4e1.jpg',
            '1993-08-05',
            false,
            false
        ),

        -- Additional variety for testing different searches
        (
            gen_random_uuid(),
            v_game_id,
            'Counterspell',
            '2ED',
            '53',
            'uncommon',
            'Instant',
            'Counter target spell.',
            '{U}{U}',
            2,
            '{"colors": ["U"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/c/s/cs12345.jpg',
            '1993-10-04',
            false,
            false
        ),
        (
            gen_random_uuid(),
            v_game_id,
            'Black Lotus',
            'LEA',
            '232',
            'rare',
            'Artifact',
            '{T}, Sacrifice Black Lotus: Add three mana of any one color.',
            '{0}',
            0,
            '{"colors": []}'::jsonb,
            'https://cards.scryfall.io/normal/front/b/d/bd8fa327-dd41-4737-8f19-2cf5eb1f7cdd.jpg',
            '1993-08-05',
            false,
            false
        ),
        (
            gen_random_uuid(),
            v_game_id,
            'Dark Ritual',
            'LEA',
            '98',
            'common',
            'Instant',
            'Add {B}{B}{B}.',
            '{B}',
            1,
            '{"colors": ["B"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/d/r/dr12345.jpg',
            '1993-08-05',
            false,
            false
        ),
        (
            gen_random_uuid(),
            v_game_id,
            'Giant Growth',
            'LEA',
            '196',
            'common',
            'Instant',
            'Target creature gets +3/+3 until end of turn.',
            '{G}',
            1,
            '{"colors": ["G"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/g/g/gg12345.jpg',
            '1993-08-05',
            false,
            false
        ),
        (
            gen_random_uuid(),
            v_game_id,
            'Ancestral Recall',
            'LEA',
            '48',
            'rare',
            'Instant',
            'Target player draws three cards.',
            '{U}',
            1,
            '{"colors": ["U"]}'::jsonb,
            'https://cards.scryfall.io/normal/front/a/r/ar12345.jpg',
            '1993-08-05',
            false,
            false
        );

    RAISE NOTICE 'Inserted 10 test cards successfully';

    -- Show summary
    RAISE NOTICE 'Current catalog count: %', (SELECT COUNT(*) FROM catalog_item);
END $$;

-- Verify insertion
SELECT
    COUNT(*) as total_cards,
    COUNT(CASE WHEN canonical_name ILIKE '%brother%' THEN 1 END) as brotherhood_cards,
    COUNT(DISTINCT set_code) as unique_sets,
    COUNT(DISTINCT rarity) as unique_rarities
FROM catalog_item;

-- Show inserted cards
SELECT
    canonical_name,
    set_code,
    rarity,
    type_line,
    cmc
FROM catalog_item
ORDER BY canonical_name;
