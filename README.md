# Decision Drain Reducer

A smart contract system that eliminates low-value choices throughout your day by automating routine decisions and batching micro-decisions into efficient review sessions.

## Overview

Decision Drain Reducer tackles decision fatigue by providing two complementary smart contracts:
- **Default Builder**: Automatically creates sensible defaults for routine actions
- **Batching Engine**: Aggregates micro-decisions into a single daily review session

## Problem Statement

Decision fatigue affects productivity and mental energy. Every small choice—what to wear, what to eat, when to respond to messages—drains cognitive resources that could be better spent on high-value decisions. This system reduces that burden by intelligently managing routine choices.

## Features

### Default Builder Contract
- Create and store default preferences for recurring decisions
- Set priority levels for different decision categories
- Update defaults based on changing preferences
- Query default settings for specific decision types
- Track decision categories and their frequencies

### Batching Engine Contract
- Queue micro-decisions for batch processing
- Schedule daily review sessions
- Process decisions in bulk to reduce cognitive load
- Track decision batches with timestamps
- Generate batch summaries and statistics
- Automatic batch creation and management

## Architecture

The system uses two independent Clarity smart contracts deployed on the Stacks blockchain:

1. **default-builder.clar**: Manages default preferences and routine decision automation
2. **batching-engine.clar**: Handles decision queuing and batch processing

Both contracts operate independently without cross-contract calls, ensuring simplicity and reliability.

## Data Structures

### Default Builder
- **Defaults Map**: Stores user preferences by category
- **Categories Map**: Tracks decision category metadata
- **User Defaults List**: Maintains list of all user default preferences

### Batching Engine
- **Decision Queue**: Stores pending decisions awaiting batch review
- **Batch Sessions**: Records of completed batch reviews
- **User Batches**: Tracks batches per user

## Key Functions

### Default Builder
- `create-default`: Set a new default preference
- `get-default`: Retrieve default for a category
- `update-default`: Modify existing default
- `delete-default`: Remove a default preference
- `list-user-defaults`: View all defaults for a user

### Batching Engine
- `queue-decision`: Add a decision to the batch queue
- `create-batch`: Create a new batch session
- `process-batch`: Review and process batched decisions
- `get-batch-summary`: View batch statistics
- `get-pending-count`: Check queue size

## Use Cases

1. **Morning Routines**: Set defaults for breakfast, workout time, commute route
2. **Work Decisions**: Batch email responses, meeting acceptance, task prioritization
3. **Shopping**: Default brands, auto-reorder thresholds, preferred vendors
4. **Social**: Default responses to common invitations, event attendance rules
5. **Personal**: Meal planning, entertainment choices, daily scheduling

## Benefits

- **Reduced Cognitive Load**: Fewer trivial decisions to make daily
- **Time Savings**: Batch processing is more efficient than individual decisions
- **Consistency**: Defaults ensure alignment with long-term preferences
- **Energy Preservation**: Save mental energy for important decisions
- **Transparency**: All decision rules stored on-chain

## Installation

```bash
# Clone the repository
git clone <repository-url>
cd decision-drain-reducer

# Check contract syntax
clarinet check

# Run tests
npm test
```

## Testing

The project includes comprehensive test suites for both contracts:

```bash
# Run all tests
npm test

# Test specific contract
npm test -- default-builder
npm test -- batching-engine
```

## Deployment

Deploy to Stacks blockchain using Clarinet:

```bash
# Deploy to devnet
clarinet deploy --devnet

# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Security Considerations

- All functions validate caller identity
- Owner-only operations protected by authorization checks
- Input validation on all public functions
- No cross-contract dependencies reduce attack surface
- Immutable decision history for audit trails

## Future Enhancements

- Machine learning integration for smarter defaults
- Collaborative decision batching for teams
- Integration with calendar and task management systems
- Analytics dashboard for decision patterns
- Mobile app interface

## Contributing

Contributions welcome! Please submit pull requests with:
- Clear description of changes
- Test coverage for new features
- Updated documentation

## License

MIT License - See LICENSE file for details

## Support

For issues, questions, or suggestions:
- Open an issue on GitHub
- Contact: [Project maintainers]

## Acknowledgments

Built with Clarinet and Clarity for the Stacks blockchain ecosystem.
