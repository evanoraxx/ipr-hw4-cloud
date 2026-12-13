[Unit]
After=network-online.target
Wants=network-online.target
[Service]
Environment=${env}
EnvironmentFile=-/etc/hw4.env
User=nobody
ExecStart=/usr/bin/python3 -u /opt/${app}.py
Restart=always
RestartSec=10
[Install]
WantedBy=multi-user.target
