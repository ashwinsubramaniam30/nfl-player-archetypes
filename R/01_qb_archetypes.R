# =============================================================================
# 01_qb_archetypes.R  (Ashwin Subramaniam)
# Quarterback archetypes: Pocket Passer, Gunslinger, Improviser, Dual-Threat.
# Each archetype is a weighted sum of z-scores; the top 10% of qualifying
# QB-seasons are tagged. Then EPA per dropback is compared across archetypes.
# =============================================================================

# ---- Shared QB inputs ---------------------------------------------------------

# Season-level NGS passing averages for QBs with 8+ games.
ngs_g = group_by(ngs_passing, season, player_gsis_id, player_display_name)
qb_ngs_season = summarize(ngs_g,
                          avg_time_to_throw      = mean(avg_time_to_throw, na.rm = TRUE),
                          aggressiveness         = mean(aggressiveness, na.rm = TRUE),
                          avg_intended_air_yards = mean(avg_intended_air_yards, na.rm = TRUE),
                          games_played           = n_distinct(week),
                          .groups = "drop")
qb_ngs_season = filter(qb_ngs_season, games_played >= 8)

# Dropbacks attributed to a QB (passer, or rusher on scrambles).
qb_dropbacks = mutate(pbp,
                      qb_id   = coalesce(passer_player_id, rusher_player_id),
                      qb_name = coalesce(passer_player_name, rusher_player_name))
qb_dropbacks = filter(qb_dropbacks, qb_dropback == 1, !is.na(qb_id))

# ---- Pocket Passer: quick release + rarely scrambles ----------------------------

scramble_g = group_by(qb_dropbacks, season, qb_id, qb_name)
scramble_rate = summarize(scramble_g,
                          dropbacks = n(),
                          scrambles = sum(qb_scramble, na.rm = TRUE),
                          scramble_rate = scrambles / dropbacks,
                          .groups = "drop")
scramble_rate = filter(scramble_rate, dropbacks >= 288)

pocket_passer_stats = select(qb_ngs_season, season, player_gsis_id, player_display_name, avg_time_to_throw, games_played)
pocket_passer_stats = inner_join(pocket_passer_stats, scramble_rate, by = c("season", "player_gsis_id" = "qb_id"))
pocket_passer_stats = mutate(pocket_passer_stats,
                             z_ttt = zscore(avg_time_to_throw),
                             z_scramble = zscore(scramble_rate),
                             pocket_passer_score = -z_ttt - z_scramble)

pocket_passers = filter(pocket_passer_stats, pocket_passer_score >= quantile(pocket_passer_score, ARCHETYPE_CUTOFF, na.rm = TRUE))
pocket_passers = arrange(pocket_passers, desc(pocket_passer_score))
pocket_passers = select(pocket_passers, season, player_gsis_id, player_display_name, pocket_passer_score,
                        z_ttt, z_scramble, avg_time_to_throw, scramble_rate)

# ---- Gunslinger: tight-window throws + deep intended air yards --------------------

gunslinger_stats = select(qb_ngs_season, season, player_gsis_id, player_display_name, aggressiveness, avg_intended_air_yards)
gunslinger_stats = mutate(gunslinger_stats,
                          z_agg = zscore(aggressiveness),
                          z_air = zscore(avg_intended_air_yards),
                          gunslinger_score = z_agg + z_air)

gunslingers = filter(gunslinger_stats, gunslinger_score >= quantile(gunslinger_score, ARCHETYPE_CUTOFF, na.rm = TRUE))
gunslingers = arrange(gunslingers, desc(gunslinger_score))

# ---- Improviser: holds the ball, faces pressure, avoids sacks, stays accurate ----

pressure_g = group_by(pfr_pass, season, pfr_player_id, pfr_player_name)
pressure_season = summarize(pressure_g,
                            times_pressured = sum(times_pressured, na.rm = TRUE),
                            times_sacked = sum(times_sacked, na.rm = TRUE),
                            .groups = "drop")
pressure_season = mutate(pressure_season, sack_rate_given_pressure = times_sacked / times_pressured)
pressure_season = left_join(pressure_season, select(id_crosswalk, gsis_id, pfr_id), by = c("pfr_player_id" = "pfr_id"))

cpoe_qbs = filter(player_stats, position == "QB")
cpoe_g = group_by(cpoe_qbs, season, player_id, player_display_name)
cpoe_season = summarize(cpoe_g, passing_cpoe = mean(passing_cpoe, na.rm = TRUE), .groups = "drop")

improviser_stats = select(qb_ngs_season, season, player_gsis_id, player_display_name, avg_time_to_throw, games_played)
improviser_stats = left_join(improviser_stats, pressure_season, by = c("season", "player_gsis_id" = "gsis_id"))
improviser_stats = left_join(improviser_stats, select(cpoe_season, season, player_id, passing_cpoe),
                             by = c("season", "player_gsis_id" = "player_id"))
improviser_stats = mutate(improviser_stats,
                          z_ttt = zscore(avg_time_to_throw),
                          z_pressure = zscore(times_pressured),
                          z_sack_given_pressure = zscore(sack_rate_given_pressure),
                          z_cpoe = zscore(passing_cpoe),
                          improviser_score = z_ttt + z_pressure - z_sack_given_pressure + 0.5 * z_cpoe)

improvisers = filter(improviser_stats, improviser_score >= quantile(improviser_score, ARCHETYPE_CUTOFF, na.rm = TRUE))
improvisers = arrange(improvisers, desc(improviser_score))

# ---- Dual-Threat: runs often and runs efficiently ---------------------------------

# Confirm real QBs by passing volume (NGS), not roster position tags.
pass_attempts = filter(ngs_passing, player_position == "QB")
pass_attempts_g = group_by(pass_attempts, season, player_gsis_id)
pass_attempts = summarize(pass_attempts_g, total_attempts = sum(attempts, na.rm = TRUE), .groups = "drop")
pass_attempts = filter(pass_attempts, total_attempts >= 100)

dropback_g = group_by(qb_dropbacks, season, qb_id)
dropback_counts = summarize(dropback_g, dropbacks = n(), games_played = n_distinct(week), .groups = "drop")

# Designed runs + scrambles.
qb_rushing = filter(pbp, rush_attempt == 1, !is.na(rusher_player_id))
qb_rushing_g = group_by(qb_rushing, season, rusher_player_id, rusher_player_name)
qb_rushing = summarize(qb_rushing_g,
                       carries = n(),
                       total_rush_yards = sum(rushing_yards, na.rm = TRUE),
                       yards_per_carry = total_rush_yards / carries,
                       rush_epa_per_play = mean(epa, na.rm = TRUE),
                       .groups = "drop")

dual_threat_stats = inner_join(qb_rushing, pass_attempts, by = c("season", "rusher_player_id" = "player_gsis_id"))
dual_threat_stats = left_join(dual_threat_stats, dropback_counts, by = c("season", "rusher_player_id" = "qb_id"))
dual_threat_stats = filter(dual_threat_stats, games_played >= 9)
dual_threat_stats = mutate(dual_threat_stats,
                           rush_rate = carries / (dropbacks + carries),
                           z_rush_rate = zscore(rush_rate),
                           z_ypc = zscore(yards_per_carry),
                           z_rush_epa = zscore(rush_epa_per_play),
                           dual_threat_score = z_rush_rate + z_rush_epa + 0.5 * z_ypc)

# NOTE: gadget QBs with real passing volume (the "Taysom Hill problem") can still qualify.
dual_threat = filter(dual_threat_stats, dual_threat_score >= quantile(dual_threat_score, ARCHETYPE_CUTOFF, na.rm = TRUE))
dual_threat = arrange(dual_threat, desc(dual_threat_score))
dual_threat = select(dual_threat, season, rusher_player_name, rusher_player_id, dual_threat_score, rush_rate,
                     yards_per_carry, rush_epa_per_play, carries, total_attempts)

# ---- EPA per dropback by archetype --------------------------------------------------

qb_epa_g = group_by(qb_dropbacks, season, qb_id)
qb_epa = summarize(qb_epa_g, epa_per_dropback = mean(epa, na.rm = TRUE), dropbacks = n(), .groups = "drop")

qb_archetypes = bind_rows(
  transmute(pocket_passers, season, qb_id = player_gsis_id, player = player_display_name, archetype = "Pocket Passer"),
  transmute(gunslingers,    season, qb_id = player_gsis_id, player = player_display_name, archetype = "Gunslinger"),
  transmute(improvisers,    season, qb_id = player_gsis_id, player = player_display_name, archetype = "Improviser"),
  transmute(dual_threat,    season, qb_id = rusher_player_id, player = rusher_player_name, archetype = "Dual-Threat")
)
qb_archetypes = left_join(qb_archetypes, qb_epa, by = c("season", "qb_id"))

qb_archetype_summary = summarize_archetype_epa(qb_archetypes, "epa_per_dropback")

qb_epa_plot = ggplot(qb_archetypes, aes(x = archetype, y = epa_per_dropback))
qb_epa_plot = qb_epa_plot + geom_boxplot() + coord_flip() +
  labs(x = "Archetype", y = "EPA per Dropback", title = "QB Performance by Archetype",
       caption = paste0("Seasons ", min(SEASONS), "-", max(SEASONS), " | Data: nflverse"))
