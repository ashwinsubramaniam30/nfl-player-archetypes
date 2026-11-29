# =============================================================================
# 02_rb_archetypes.R  (Naveen Narayanaswami)
# Running back archetypes: Power Back, Receiving Back, Elusive Back.
# This is Naveen's code as written (same objects, same assignment style, same
# 72-carry minimum and 0.90 cutoffs). Data loading lives in 00_setup.R. Changes
# needed to run it in the repo pipeline are marked "# REPO:".
# =============================================================================

## Power Backs

#note 56-72 carries minimum
running = filter(pbp, play_type == 'run')
running_g = group_by(running, rusher_player_id, rusher_player_name, season)
rbacks = mutate(running_g, 'season_carries' = n())
rbacks1 = filter(rbacks, season_carries >= 72)
running_u7 = filter(rbacks1, ydstogo <= 7)
running_u7_g = group_by(running_u7, rusher_player_id, rusher_player_name, season, season_carries)
runners_summ_count = summarize(running_u7_g, carries_u7 = n())
runners_summ_count = arrange(runners_summ_count, desc(carries_u7))
runners_summ_count = mutate(runners_summ_count, u7_carry_rate = carries_u7/season_carries)
runners_summ_count = left_join(runners_summ_count, rosters, by = c('rusher_player_id' = 'gsis_id', 'season'))
rb_summ_count = filter(runners_summ_count, position == 'RB')
pback = dplyr::filter(rb_summ_count, u7_carry_rate >= quantile(runners_summ_count$u7_carry_rate, probs = 0.90))
rushgroups = group_by(pbp, rusher_player_name, rusher_player_id, season)
rushepa = summarize(rushgroups, total_rush_epa = sum(epa), 'szn_carries' = n())

passgroups = group_by(pbp, receiver_player_name, receiver_player_id, season)
passepa = summarize(passgroups, total_pass_epa = sum(epa), 'total_catches' = n())

pback = left_join(pback, rushepa, by = c('rusher_player_id', 'rusher_player_name', 'season'))
pback = select(pback, rusher_player_id, rusher_player_name, season, total_rush_epa, season_carries)

pback = left_join(pback, passepa, by = c('rusher_player_id' = 'receiver_player_id', 'rusher_player_name' = 'receiver_player_name', 'season'))

pback = select(pback, rusher_player_id, rusher_player_name, season, total_rush_epa, season_carries, total_catches, total_pass_epa)

pback$epa_sum = pback$total_rush_epa + pback$total_pass_epa
pback$touches = pback$season_carries + pback$total_catches
pback$epa = pback$epa_sum/pback$touches

pback = arrange(pback, desc(epa))

## Receiving Backs

passing = filter(pbp, play_type == 'pass')
passing_g = group_by(passing, receiver_player_id, receiver_player_name, season)
passing_summ = summarize(passing_g, 'szn_targets' = n())
rbacks_summ = summarize(rbacks, 'szn_carries' = n())

rbacks_pass = left_join(rbacks_summ, passing_summ, by = c('rusher_player_id' = 'receiver_player_id', 'rusher_player_name' = 'receiver_player_name', 'season'))
passing_backs = filter(rbacks_pass, szn_carries >= 72)
passing_roster = left_join(passing_backs, rosters, by = c('rusher_player_id' = 'gsis_id', 'season'))
passing_rbs_team_wrong = filter(passing_roster, position == 'RB')
# REPO: case_match() instead of recode_values() (same recode, works on dplyr 1.1+)
passing_rbs = mutate(passing_rbs_team_wrong, team = case_match(team, 'LAR' ~ 'LA', 'SD' ~ 'LAC', 'OAK' ~ 'LV', .default = team))

teams = group_by(passing, posteam, season)
team_passing = summarize(teams, 'team_throws' = sum(pass_attempt))
pass_receiving = left_join(passing_rbs, team_passing, by = c('team' = 'posteam', 'season'))
pass_receiving$target_rate = pass_receiving$szn_targets/pass_receiving$team_throws
rec_backs = dplyr::filter(pass_receiving, target_rate >= quantile(pass_receiving$target_rate, probs = 0.90))
rec_backs_imp = select(rec_backs, rusher_player_id, rusher_player_name, season, szn_targets, target_rate)

rec_backs_imp = left_join(rec_backs_imp, rushepa, by = c('rusher_player_id', 'rusher_player_name', 'season'))
rec_backs_imp = select(rec_backs_imp, rusher_player_id, rusher_player_name, season, total_rush_epa, szn_carries)

rec_backs_imp = left_join(rec_backs_imp, passepa, by = c('rusher_player_id' = 'receiver_player_id', 'rusher_player_name' = 'receiver_player_name', 'season'))

rec_backs_imp = select(rec_backs_imp, rusher_player_id, rusher_player_name, season, total_rush_epa, szn_carries, total_catches, total_pass_epa)

rec_backs_imp$epa_sum = rec_backs_imp$total_rush_epa + rec_backs_imp$total_pass_epa
rec_backs_imp$touches = rec_backs_imp$szn_carries + rec_backs_imp$total_catches
rec_backs_imp$epa = rec_backs_imp$epa_sum/rec_backs_imp$touches

rec_backs_imp = arrange(rec_backs_imp, desc(epa))

## Elusive Backs

# REPO: adv_stats_rush is loaded as pfr_rush in 00_setup.R
adv_stats_rushg = group_by(pfr_rush, season, pfr_player_id, pfr_player_name)
asrush_summ = summarize(adv_stats_rushg, 'szn_carries' = sum(carries), 'total_rush_broken' = sum(rushing_broken_tackles))
asrush_rbs = filter(asrush_summ, szn_carries >= 72)
asrush_rbs$broken_tackle_per_carry = asrush_rbs$total_rush_broken/asrush_rbs$szn_carries
# REPO: named rb_positions so the shared `positions` table used by the WR script is not overwritten
rb_positions = select(rosters, full_name, position, season)
asrush_rbs = left_join(asrush_rbs, rb_positions, by = c('pfr_player_name' = 'full_name', 'season'))
asrush_rbs_only = filter(asrush_rbs, position == 'RB')
elusive_backs = dplyr::filter(asrush_rbs_only, broken_tackle_per_carry >= quantile(asrush_rbs_only$broken_tackle_per_carry, probs = 0.90))
elusive_backs = arrange(elusive_backs, desc(broken_tackle_per_carry))

# REPO: the PFR table has no rusher_player_id / rusher_player_name, so map the
# PFR id to a GSIS id first, then join the play-by-play EPA tables as written.
elusive_backs = ungroup(elusive_backs)
elusive_backs = left_join(elusive_backs, select(id_crosswalk, gsis_id, pfr_id), by = c('pfr_player_id' = 'pfr_id'))
elusive_backs = rename(elusive_backs, rusher_player_id = gsis_id)
elusive_backs = select(elusive_backs, -szn_carries)
elusive_backs = left_join(elusive_backs, ungroup(rushepa), by = c('rusher_player_id', 'season'))
elusive_backs = select(elusive_backs, rusher_player_id, rusher_player_name, season, total_rush_epa, szn_carries)

elusive_backs = left_join(elusive_backs, ungroup(passepa), by = c('rusher_player_id' = 'receiver_player_id', 'rusher_player_name' = 'receiver_player_name', 'season'))

elusive_backs = select(elusive_backs, rusher_player_id, rusher_player_name, season, total_rush_epa, szn_carries, total_catches, total_pass_epa)

elusive_backs$epa_sum = elusive_backs$total_rush_epa + elusive_backs$total_pass_epa
elusive_backs$touches = elusive_backs$szn_carries + elusive_backs$total_catches
elusive_backs$epa = elusive_backs$epa_sum/elusive_backs$touches

elusive_backs = arrange(elusive_backs, desc(epa))

## EPA per touch by archetype (REPO: tables run_all.R expects)

pback = ungroup(pback)
rec_backs_imp = ungroup(rec_backs_imp)
elusive_backs = ungroup(elusive_backs)

pback_out = transmute(pback, season, rb_id = rusher_player_id, player = rusher_player_name, total_rush_epa, szn_carries = season_carries, total_pass_epa, szn_targets = total_catches, epa_sum, touches, epa_per_touch = epa, archetype = 'Power Back')
rec_out = transmute(rec_backs_imp, season, rb_id = rusher_player_id, player = rusher_player_name, total_rush_epa, szn_carries, total_pass_epa, szn_targets = total_catches, epa_sum, touches, epa_per_touch = epa, archetype = 'Receiving Back')
elusive_out = transmute(elusive_backs, season, rb_id = rusher_player_id, player = rusher_player_name, total_rush_epa, szn_carries, total_pass_epa, szn_targets = total_catches, epa_sum, touches, epa_per_touch = epa, archetype = 'Elusive Back')
rb_archetypes = bind_rows(pback_out, rec_out, elusive_out)

rb_archetype_summary = summarize_archetype_epa(rb_archetypes, "epa_per_touch", "touches")

rb_epa_plot = ggplot(rb_archetypes, aes(x = archetype, y = epa_per_touch))
rb_epa_plot = rb_epa_plot + geom_boxplot() + coord_flip() +
  labs(x = "Archetype", y = "EPA per Touch", title = "RB Performance by Archetype",
       caption = paste0("Seasons ", min(SEASONS), "-", max(SEASONS), " | Data: nflverse"))
