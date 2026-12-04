{
  imports = [
    ./packages.nix
    ./newrelic-brief.nix
    ./tariff-dumps.nix
  ];

  features.work = true;
  features.knowledgeBase = true;

  # Let an in-flight batch finish. The timer picks up the new command next run.
  systemd.user.services.knowledge-base.Unit."X-RestartIfChanged" = false;
}
