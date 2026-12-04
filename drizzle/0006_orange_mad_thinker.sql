ALTER TABLE `direct_auto_configs` MODIFY COLUMN `exchange` varchar(32) NOT NULL DEFAULT 'mexc';--> statement-breakpoint
ALTER TABLE `direct_auto_configs` MODIFY COLUMN `environment` enum('live') NOT NULL;--> statement-breakpoint
ALTER TABLE `direct_order_logs` MODIFY COLUMN `environment` enum('live') NOT NULL;--> statement-breakpoint
ALTER TABLE `exchange_accounts` MODIFY COLUMN `exchange` varchar(32) NOT NULL DEFAULT 'mexc';--> statement-breakpoint
ALTER TABLE `exchange_accounts` MODIFY COLUMN `environment` enum('live') NOT NULL;