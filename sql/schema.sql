CREATE TABLE IF NOT EXISTS `gk_campath_paths` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `name` VARCHAR(64) NOT NULL,
  `label` VARCHAR(128) NOT NULL DEFAULT '',
  `total_duration` INT NOT NULL DEFAULT 0,
  `return_duration` INT NOT NULL DEFAULT 1000,
  `start_mode` VARCHAR(32) NOT NULL DEFAULT 'default',
  `return_mode` VARCHAR(32) NOT NULL DEFAULT 'direct',
  `return_fade` TINYINT(1) NOT NULL DEFAULT 0,
  `return_loop_transition` INT NOT NULL DEFAULT 3000,
  `return_loop_hold` INT NOT NULL DEFAULT 0,
  `points` LONGTEXT NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_gk_campath_paths_name` (`name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
