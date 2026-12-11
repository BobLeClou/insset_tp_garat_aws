################################################################################
# 3. Policies de scaling + alarmes CloudWatch
#
# CloudWatch collecte le CPU moyen de toutes les instances de l'ASG.
#   CPU moyen >= 20 % pendant 2 x 60 s  --> alarme "high" --> +1 instance
#   CPU moyen <  20 % pendant 2 x 60 s  --> alarme "low"  --> -1 instance
# Les bornes min_size / max_size (1..2) empêchent d'aller trop loin.
# Au repos, l'alarme "low" reste en état ALARM : c'est normal, l'ASG est déjà
# au minimum et ne peut pas descendre plus bas.
################################################################################

### Policies : QUOI faire

resource "aws_autoscaling_policy" "scale_out" {
  name                   = "${var.app_name}-scale-out"
  autoscaling_group_name = aws_autoscaling_group.this.name
  policy_type            = "SimpleScaling"
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = 1
  cooldown               = var.scaling_cooldown
}

resource "aws_autoscaling_policy" "scale_in" {
  name                   = "${var.app_name}-scale-in"
  autoscaling_group_name = aws_autoscaling_group.this.name
  policy_type            = "SimpleScaling"
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = -1
  cooldown               = var.scaling_cooldown
}

### Alarmes : QUAND le faire

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${var.app_name}-cpu-high"
  alarm_description   = "CPU moyen de l'ASG >= ${var.cpu_scale_out_threshold}% : ajoute une instance"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = var.alarm_period
  evaluation_periods  = var.alarm_evaluation_periods
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = var.cpu_scale_out_threshold

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.this.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_out.arn]
}

resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "${var.app_name}-cpu-low"
  alarm_description   = "CPU moyen de l'ASG < ${var.cpu_scale_in_threshold}% : retire une instance"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = var.alarm_period
  evaluation_periods  = var.alarm_evaluation_periods
  comparison_operator = "LessThanThreshold"
  threshold           = var.cpu_scale_in_threshold

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.this.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_in.arn]
}
