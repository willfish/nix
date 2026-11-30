{
  imports = [
    ./packages.nix
    ./daily-workflow.nix
    ./newrelic-brief.nix
  ];

  features.work = true;
  features.knowledgeBase = true;

  # Let an in-flight batch finish. The timer picks up the new command next run.
  systemd.user.services.knowledge-base.Unit."X-RestartIfChanged" = false;
}
