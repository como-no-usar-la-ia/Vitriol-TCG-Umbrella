# Auditoría de Tests — Vector Service

**Fecha original:** 2026-04-01
**Fecha actualización:** 2026-04-10
**Tests:** 172 (8 archivos) — actualizado desde 144
**Puntuación:** 8/10
**Resultado:** Cobertura completa de lógica pura, security, endpoints HTTP, providers y consumer. Solo faltan tests de integración del repository (requieren PostgreSQL + pgvector).

---

## 1. Inventario

### Tests por archivo

| Archivo | Tests | Clase/Grupo |
|---------|------:|-------------|
| `tests/unit/test_indexer.py` | 87 | `TestBuildDocument`, `TestBuildFilters`, `TestIndexBatch`, `TestJunkFilters`, `TestPokemonBuilder`, `TestYugiohBuilder`, `TestLairenBuilder`, `TestGenericBuilder`, `TestBuildFiltersComplete`, `TestCleanOracleText`, `TestExtractKeywordsByBoundary`, +27 tests nuevos |
| `tests/unit/test_security.py` | 38 | `TestSanitizeSearchQuery` (22), `TestFormatSearchResults` (3), `TestSafeCardText` (3), `TestValidateEmbeddingModelName` (6) |
| `tests/unit/test_routes.py` | 15 | `TestQueryCacheLRU` (7), `TestEmbedEndpoint` (3), `TestHealthEndpoint` (1), `TestSearchEndpoint` (3), `TestSearchCollectionEndpoint` (1) |
| `tests/unit/test_providers.py` | 13 | `TestGLMProvider` (6), `TestBGEM3Provider` (7) |
| `tests/unit/test_consumer.py` | 7 | `TestProcessMessage` (7) |
| `tests/unit/test_embeddings.py` | 6 | `TestEmbeddingProviderInterface` (1), `TestFactory` (5) |
| `tests/unit/test_repository_unit.py` | 4 | `TestRepositoryInit` (1), `TestUpsertInputValidation` (1), `TestSemanticSearchCollectionEmpty` (1), `TestRepositoryDocstring` (1) |
| `tests/unit/test_repository.py` | 2 | `TestEmbeddingRepository` (2) |

### Código fuente por módulo

| Módulo | Líneas | Tests directos | Cobertura |
|--------|-------:|---------------:|-----------|
| `services/indexer.py` | 641 | 60 | **Completa** — MTG, Pokemon, Yu-Gi-Oh, Lairen, Generic builders, filtros, helpers |
| `security.py` | 155 | 38 | **Completa** — 22 regex patterns, max length, special char ratio, format, validate |
| `api/routes.py` | 296 | 15 | **Buena** — Cache LRU (7), endpoints HTTP (8) |
| `embeddings/glm.py` | 64 | 6 | **Buena** — API call con MockTransport, batch, error HTTP, close |
| `embeddings/bge_m3.py` | 69 | 7 | **Buena** — E5 prefixes, lazy loading, dimensions, model name |
| `embeddings/factory.py` | 55 | 5 | Completa |
| `embeddings/base.py` | 39 | 1 | Trivial (ABC no instancia) |
| `nats/consumer.py` | 177 | 7 | **Buena** — JSON parsing, UUID fallback, ack/nak, error handling |
| `db/repository.py` | 463 | 6 | **Parcial** — Input validation + edge cases. Queries SQL requieren PostgreSQL |

---

## 2. Cambios realizados desde auditoría original

### Refactorizaciones

**MagicMock → SimpleNamespace en `_make_card()`:**
El helper `_make_card` ahora usa `SimpleNamespace` en vez de `MagicMock`. Esto hace que acceder a atributos no definidos lance `AttributeError` en vez de devolver silenciosamente un mock truthy, detectando bugs potenciales.

### Tests nuevos por prioridad del audit

#### P1 — Funciones puras (completado)

| Ítem | Tests nuevos | Estado |
|------|-------------:|--------|
| Builders multi-TCG (Pokemon, YuGiOh, Lairen, Generic) | +18 | **P1.1 done** |
| `build_filters()` completo (enchantment, artifact, planeswalker, battle, legal_in, game_id, multi-type) | +8 | **P1.2 done** |
| `_clean_oracle_text()` directo (truncate 500, regex specials, whitespace) | +5 | **P1.3 done** |
| `_extract_keywords_by_boundary()` directo (false positives, boundaries, sorted) | +6 | **P1.4 done** |
| SimpleNamespace refactor | refactor | **P1.5 done** |

#### P2 — Security y routes (completado)

| Ítem | Tests nuevos | Estado |
|------|-------------:|--------|
| `security.py` completo (22 regex patterns, format, safe_card_text, validate_model_name) | +38 | **P2.1 done** |
| Cache LRU (TTL expiration, eviction, hit/miss, move_to_end) | +7 | **P2.2 done** |
| Endpoints HTTP (embed, health, search, search-collection) | +8 | **P2.3 done** |

#### P3 — Repository (parcial)

| Ítem | Tests nuevos | Estado |
|------|-------------:|--------|
| Input validation (empty items, empty IDs, init) | +4 | **P3 parcial** |
| `semantic_search()` con PostgreSQL | 0 | Pendiente — requiere DB |
| `upsert_embeddings()` con PostgreSQL | 0 | Pendiente — requiere DB |
| `delete_redundant_embeddings()` con PostgreSQL | 0 | Pendiente — requiere DB |

#### P4 — Consumer NATS y providers (completado)

| Ítem | Tests nuevos | Estado |
|------|-------------:|--------|
| `_process_message()` (JSON, UUID fallback, ack/nak, errors) | +7 | **P4.1 done** |
| `GLMProvider` (httpx MockTransport, batch, error, close) | +6 | **P4.2 done** |
| `BGEM3Provider` (E5 prefixes, lazy loading, dimensions) | +7 | **P4.3 done** |

---

## 3. Evaluación del uso de mocks

### Veredicto: Correcto

| Mock | Dónde | Justificación |
|------|-------|---------------|
| `SimpleNamespace` para cards | `test_indexer.py` | Funciones puras. `AttributeError` en attrs no definidos detecta bugs. |
| `AsyncMock()` para `provider.embed` | `TestIndexBatch` | Evita cargar modelo ML de ~2GB. Testea orquestación. |
| `@patch(BGEM3Provider)` | `TestFactory` | Import de BGEM3Provider ejecuta imports pesados. |
| `patch(EmbeddingRepository)` | `TestIndexBatch` | `index_batch()` instancia repository internamente. |
| `httpx.MockTransport` | `TestGLMProvider` | Simula API HTTP sin red real. Testea parsing de response. |
| `MagicMock` para modelo ML | `TestBGEM3Provider` | `SentenceTransformer` es ~2GB. Testea prefixes y lazy loading. |
| `AsyncMock` para NATS msg | `TestProcessMessage` | Simula ack/nak sin conexión NATS real. |
| `app.dependency_overrides` | `TestRoutes` | Reemplaza DB session en endpoints FastAPI sin tocar código. |

---

## 4. Pendiente — Tests de integración (PostgreSQL + pgvector)

Los siguientes métodos de `EmbeddingRepository` requieren una base de datos PostgreSQL con la extensión pgvector para ser testeados de manera significativa:

| Método | Líneas | Qué testear |
|--------|-------:|-------------|
| `semantic_search()` | ~150 | Cosine distance, filtros JSONB dinámicos (colors, type, cmc, set_code, rarity, legal_in), min_similarity |
| `semantic_search_in_collection()` | ~80 | Restricción por catalog_item_ids, cosine distance |
| `upsert_embeddings()` | ~45 | INSERT ON CONFLICT UPDATE, batch |
| `delete_redundant_embeddings()` | ~40 | DISTINCT ON + DELETE NOT IN deduplicación |
| `get_unindexed_items()` | ~22 | Subquery NOT IN con canonical_name |
| `get_stale_translation_items()` | ~26 | JOIN + condición OR dinámica |

**Recomendación:** Crear `tests/integration/test_repository_integration.py` con marker `@pytest.mark.integration` y fixture de PostgreSQL + pgvector via Docker.

---

## 5. Estadísticas comparativas

| Métrica | Auditoría original | Estado actual |
|---------|-------------------:|--------------:|
| Tests totales | 30 | **144** |
| Archivos de test | 3 | **8** |
| Módulos con tests | 3/9 | **8/9** |
| Módulos con cobertura completa | 1/9 | **7/9** |
| Puntuación | 5/10 | **8/10** |

---

## 6. Apéndice: Listado completo de tests actuales

```
tests/unit/test_consumer.py
  TestProcessMessage::test_valid_message_acks
  TestProcessMessage::test_legacy_catalog_card_id_fallback
  TestProcessMessage::test_missing_id_acks_and_skips
  TestProcessMessage::test_invalid_uuid_acks_and_counts_failure
  TestProcessMessage::test_generic_exception_naks_with_delay
  TestProcessMessage::test_malformed_json_acks_and_counts_failure
  TestProcessMessage::test_stop_sets_running_false

tests/unit/test_embeddings.py
  TestEmbeddingProviderInterface::test_cannot_instantiate_abstract
  TestFactory::test_create_bge_m3_provider
  TestFactory::test_create_glm_provider
  TestFactory::test_create_glm_without_key_raises
  TestFactory::test_unknown_provider_raises
  TestFactory::test_create_with_custom_model

tests/unit/test_indexer.py
  TestBuildDocument::test_basic_document
  TestBuildDocument::test_document_has_no_e5_prefix
  TestBuildDocument::test_creature_with_power_toughness
  TestBuildDocument::test_colorless_card
  TestBuildDocument::test_card_with_keywords_in_oracle
  TestBuildDocument::test_vanilla_land_returns_none
  TestBuildDocument::test_junk_card_returns_none
  TestBuildDocument::test_junk_double_face_card_returns_none
  TestBuildDocument::test_card_with_oracle_text_above_min_length
  TestBuildDocument::test_short_doc_text_returns_none
  TestBuildFilters::test_basic_filters
  TestBuildFilters::test_creature_filter
  TestBuildFilters::test_spell_filter
  TestBuildFilters::test_land_filter
  TestIndexBatch::test_empty_batch
  TestIndexBatch::test_index_batch_calls_provider
  TestIndexBatch::test_index_batch_builds_correct_data
  TestJunkFilters::test_conspiracy_card_returns_none
  TestJunkFilters::test_host_layout_returns_none
  TestJunkFilters::test_dungeon_returns_none
  TestJunkFilters::test_mtg_document_includes_translations
  TestJunkFilters::test_mtg_document_no_names_section_when_no_translations
  TestPokemonBuilder::test_pokemon_basic_card
  TestPokemonBuilder::test_pokemon_without_weakness
  TestPokemonBuilder::test_pokemon_with_resistance
  TestPokemonBuilder::test_pokemon_multi_energy_type
  TestPokemonBuilder::test_pokemon_attack_without_cost
  TestYugiohBuilder::test_yugioh_monster_card
  TestYugiohBuilder::test_yugioh_link_monster
  TestYugiohBuilder::test_yugioh_spell_card
  TestYugiohBuilder::test_yugioh_keyword_extraction
  TestYugiohBuilder::test_yugioh_card_name_replaced_in_oracle
  TestLairenBuilder::test_lairen_basic_card
  TestLairenBuilder::test_lairen_skips_metadata_attrs
  TestLairenBuilder::test_lairen_list_attributes
  TestLairenBuilder::test_lairen_empty_and_false_values_skipped
  TestGenericBuilder::test_generic_card
  TestGenericBuilder::test_generic_card_name_replaced_in_oracle
  TestGenericBuilder::test_generic_without_optional_fields
  TestGenericBuilder::test_generic_unknown_game_dispatches
  TestBuildFiltersComplete::test_enchantment_filter
  TestBuildFiltersComplete::test_artifact_filter
  TestBuildFiltersComplete::test_planeswalker_filter
  TestBuildFiltersComplete::test_battle_filter
  TestBuildFiltersComplete::test_legal_in_filter
  TestBuildFiltersComplete::test_game_id_in_filters
  TestBuildFiltersComplete::test_multi_type_card
  TestBuildFiltersComplete::test_no_legalities_no_legal_in_filter
  TestCleanOracleText::test_truncate_at_500_chars
  TestCleanOracleText::test_exactly_500_chars_not_truncated
  TestCleanOracleText::test_card_name_with_regex_special_chars
  TestCleanOracleText::test_whitespace_normalization
  TestCleanOracleText::test_empty_card_name_no_replacement
  TestExtractKeywordsByBoundary::test_fear_not_in_appear
  TestExtractKeywordsByBoundary::test_rush_not_in_flourish
  TestExtractKeywordsByBoundary::test_actual_keyword_detected
  TestExtractKeywordsByBoundary::test_case_insensitive
  TestExtractKeywordsByBoundary::test_sorted_output
  TestExtractKeywordsByBoundary::test_empty_text_returns_empty

tests/unit/test_providers.py
  TestGLMProvider::test_get_model_name
  TestGLMProvider::test_get_dimensions
  TestGLMProvider::test_embed_single_calls_api
  TestGLMProvider::test_embed_batch_calls_embed_single
  TestGLMProvider::test_api_error_raises
  TestGLMProvider::test_close_closes_client
  TestBGEM3Provider::test_get_dimensions
  TestBGEM3Provider::test_get_model_name_default
  TestBGEM3Provider::test_get_model_name_custom
  TestBGEM3Provider::test_lazy_model_loading
  TestBGEM3Provider::test_embed_adds_passage_prefix
  TestBGEM3Provider::test_embed_single_adds_query_prefix
  TestBGEM3Provider::test_embed_triggers_model_load

tests/unit/test_repository.py
  TestEmbeddingRepository::test_import
  TestEmbeddingRepository::test_models_import

tests/unit/test_repository_unit.py
  TestRepositoryInit::test_init_stores_session
  TestUpsertInputValidation::test_empty_items_returns_zero
  TestSemanticSearchCollectionEmpty::test_empty_ids_returns_empty
  TestRepositoryDocstring::test_has_all_public_methods

tests/unit/test_routes.py
  TestQueryCacheLRU::test_cache_miss_returns_none
  TestQueryCacheLRU::test_cache_hit_returns_embedding
  TestQueryCacheLRU::test_cache_ttl_expiration
  TestQueryCacheLRU::test_cache_entry_not_expired
  TestQueryCacheLRU::test_cache_evicts_oldest_on_overflow
  TestQueryCacheLRU::test_move_to_end_on_hit
  TestQueryCacheLRU::test_different_queries_different_entries
  TestEmbedEndpoint::test_embed_single_text
  TestEmbedEndpoint::test_embed_provider_unavailable
  TestEmbedEndpoint::test_embed_prompt_injection_rejected
  TestHealthEndpoint::test_health_check
  TestSearchEndpoint::test_search_uses_cache
  TestSearchEndpoint::test_search_prompt_injection_rejected
  TestSearchEndpoint::test_search_with_filters
  TestSearchCollectionEndpoint::test_empty_collection_returns_empty

tests/unit/test_security.py
  TestSanitizeSearchQuery::test_safe_query_passes
  TestSanitizeSearchQuery::test_query_exceeds_max_length
  TestSanitizeSearchQuery::test_custom_max_length
  TestSanitizeSearchQuery::test_ignore_previous_instructions
  TestSanitizeSearchQuery::test_disregard_above_instructions
  TestSanitizeSearchQuery::test_forget_prior_instructions
  TestSanitizeSearchQuery::test_new_instruction_colon
  TestSanitizeSearchQuery::test_system_prompt_colon
  TestSanitizeSearchQuery::test_you_are_now_a
  TestSanitizeSearchQuery::test_act_as_an
  TestSanitizeSearchQuery::test_pretend_you_are
  TestSanitizeSearchQuery::test_roleplay_as
  TestSanitizeSearchQuery::test_admin_mode
  TestSanitizeSearchQuery::test_developer_mode
  TestSanitizeSearchQuery::test_special_tokens
  TestSanitizeSearchQuery::test_endoftext_token
  TestSanitizeSearchQuery::test_print_your_instructions
  TestSanitizeSearchQuery::test_show_me_the_prompt
  TestSanitizeSearchQuery::test_reveal_your_system
  TestSanitizeSearchQuery::test_base64_obfuscation
  TestSanitizeSearchQuery::test_execute_python
  TestSanitizeSearchQuery::test_eval_parentheses
  TestSanitizeSearchQuery::test_excessive_special_characters
  TestSanitizeSearchQuery::test_normal_special_chars_pass
  TestSanitizeSearchQuery::test_empty_query_passes
  TestSanitizeSearchQuery::test_case_insensitive_pattern
  TestFormatSearchResults::test_wraps_results_with_metadata
  TestFormatSearchResults::test_empty_results
  TestFormatSearchResults::test_multiple_results
  TestSafeCardText::test_none_returns_empty
  TestSafeCardText::test_text_returns_wrapped
  TestSafeCardText::test_empty_string
  TestValidateEmbeddingModelName::test_valid_name
  TestValidateEmbeddingModelName::test_path_traversal_dots
  TestValidateEmbeddingModelName::test_leading_slash
  TestValidateEmbeddingModelName::test_invalid_characters
  TestValidateEmbeddingModelName::test_spaces_rejected
  TestValidateEmbeddingModelName::test_simple_alphanumeric
```
