-- Destructive cleanup: remove legacy Demo credentials, configs, and order logs.
-- Take a backup and confirm no legacy Demo data is needed before applying.
DELETE FROM `exchange_accounts` WHERE `environment` = 'demo';
--> statement-breakpoint
DELETE FROM `direct_auto_configs` WHERE `environment` = 'demo';
--> statement-breakpoint
DELETE FROM `direct_order_logs` WHERE `environment` = 'demo';
--> statement-breakpoint
ALTER TABLE `exchange_accounts` MODIFY COLUMN `environment` enum('live') NOT NULL;
--> statement-breakpoint
ALTER TABLE `direct_auto_configs` MODIFY COLUMN `environment` enum('live') NOT NULL;
--> statement-breakpoint
ALTER TABLE `direct_order_logs` MODIFY COLUMN `environment` enum('live') NOT NULL;
